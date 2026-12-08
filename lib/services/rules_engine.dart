import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/mail_rule.dart';
import '../providers/mail_providers.dart';
import '../providers/rules_providers.dart';
import 'mail_hub.dart';

class RulesEngine {
  static bool _match(MimeMessage m, MailRule r) {
    final q = r.contains.trim().toLowerCase();
    if (q.isEmpty) return false;
    final s = senderOf(m);
    final from = '${s?.personalName ?? ''} ${s?.email ?? ''}'.toLowerCase();
    final subj = subjectOf(m).toLowerCase();
    switch (r.field) {
      case 'from':
        return from.contains(q);
      case 'subject':
        return subj.contains(q);
      default:
        return from.contains(q) || subj.contains(q);
    }
  }

  static Future<int> apply(WidgetRef ref, List<MimeMessage> messages, {String? folderPath}) async {
    final rules = ref.read(rulesProvider).where((r) => r.enabled).toList();
    if (rules.isEmpty || messages.isEmpty) return 0;

    final service = ref.read(hubProvider);
    if (!service.anyConnected) return 0;

    final folders = ref.read(foldersProvider).asData?.value ?? const <Mailbox>[];
    final owner = ref.read(currentAccountProvider)?.id;
    final notifier = ref.read(messagesProvider.notifier);

    var pool = [...messages];
    var applied = 0;

    for (final r in rules) {
      var matched = pool.where((m) => _match(m, r)).toList();
      if ((r.action == 'move') && owner != null) {
        matched = matched.where((m) => (accountOf(m) ?? owner) == owner).toList();
      }
      if (matched.isEmpty) continue;
      final keys = matched.map(msgKey).toSet();
      try {
        switch (r.action) {
          case 'move':
            Mailbox? target;
            for (final f in folders) {
              if (f.path == r.targetFolder) {
                target = f;
                break;
              }
            }
            if (target == null) continue;
            await service.moveBulk(matched, target, folderPath: folderPath);
            notifier.removeItems(keys);
            break;
          case 'delete':
            await service.removeBulk(matched, folderPath: folderPath);
            notifier.removeItems(keys);
            break;
          case 'flag':
            await service.setFlaggedBulk(matched, true, folderPath: folderPath);
            notifier.markFlaggedBulk(keys, true);
            break;
          default:
            await service.setSeenBulk(matched, true, folderPath: folderPath);
            notifier.markSeenBulk(keys, true);
        }
        applied += matched.length;
        pool = pool.where((m) => !keys.contains(msgKey(m))).toList();
      } catch (_) {
        continue;
      }
    }
    return applied;
  }
}
