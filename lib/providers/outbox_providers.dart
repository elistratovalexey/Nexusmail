import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/mime_builder.dart';
import '../services/outbox_store.dart';
import 'mail_providers.dart';

class OutboxNotifier extends StateNotifier<List<OutboxItem>> {
  OutboxNotifier() : super(const []) {
    reload();
  }

  Future<void> reload() async {
    final l = await OutboxStore.load();
    if (mounted) state = l;
  }

  Future<void> add({
    required String accountId,
    required MailAddress from,
    required String to,
    String cc = '',
    String bcc = '',
    required String subject,
    required String body,
    List<OutgoingAttachment> attachments = const [],
    String? inReplyTo,
    DateTime? sendAfter,
  }) async {
    await OutboxStore.add(
      accountId: accountId,
      from: from,
      to: to,
      cc: cc,
      bcc: bcc,
      subject: subject,
      body: body,
      attachments: attachments,
      inReplyTo: inReplyTo,
      sendAfter: sendAfter,
    );
    await reload();
  }

  Future<void> remove(String id) async {
    await OutboxStore.remove(id);
    await reload();
  }

  Future<void> sendNow(String id) async {
    for (final it in state) {
      if (it.id == id) {
        await OutboxStore.update(it.copyWith(clearSchedule: true));
        break;
      }
    }
    await reload();
  }

  Future<int> flush(WidgetRef ref) async {
    final service = ref.read(mailServiceProvider);
    if (!service.isConnected) return 0;
    final acc = ref.read(currentAccountProvider)?.id;
    var sent = 0;
    for (final it in List<OutboxItem>.from(state)) {
      if (acc != null && it.accountId != acc) continue;
      if (it.sendAfter != null && it.sendAfter!.isAfter(DateTime.now())) continue;
      try {
        await service.sendQueued(it);
        await OutboxStore.remove(it.id);
        sent++;
      } catch (e) {
        await OutboxStore.update(it.copyWith(attempts: it.attempts + 1, lastError: '$e'));
      }
    }
    await reload();
    return sent;
  }
}

final outboxProvider = StateNotifierProvider<OutboxNotifier, List<OutboxItem>>((ref) => OutboxNotifier());
