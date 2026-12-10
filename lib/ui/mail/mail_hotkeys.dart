import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../../providers/mail_providers.dart';
import '../../providers/snooze_providers.dart';
import '../../providers/ui_providers.dart';
import '../screens/compose_screen.dart';
import '../screens/search_screen.dart';
import '../screens/shortcuts_screen.dart';
import '../components/command_palette.dart';

MimeMessage? currentMessage(WidgetRef ref) => ref.read(selectedMessageProvider);

Future<String> quoteFor(WidgetRef ref, MimeMessage m) async {
  try {
    final st = await ref.read(hubProvider).openMessage(m);
    final body = st.plain.isNotEmpty ? st.plain : (st.html ?? '');
    final lines = body.split('\n').map((l) => '> $l').join('\n');
    return '${st.date} ${st.fromName} <${st.fromEmail}>:\n$lines';
  } catch (_) {
    return '';
  }
}

Future<void> replyTo(BuildContext context, WidgetRef ref, MimeMessage m, {bool all = false, bool forward = false}) async {
  final q = await quoteFor(ref, m);
  if (!context.mounted) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(
    original: m, quotedText: q, isForward: forward, initialReplyAll: all)));
}

Future<void> moveToKind(WidgetRef ref, List<MimeMessage> msgs, String kind) async {
  final folders = ref.read(foldersProvider).asData?.value ?? const <Mailbox>[];
  Mailbox? target;
  for (final f in folders) {
    final l = f.path.toLowerCase();
    if (kind == 'arch' && l.contains('arch')) { target = f; break; }
    if (kind == 'junk' && (l.contains('junk') || l.contains('spam') || l.contains('спам'))) { target = f; break; }
  }
  if (target == null) return;
  final keys = msgs.map(msgKey).toSet();
  try {
    await ref.read(hubProvider).moveBulk(msgs, target, folderPath: ref.read(selectedFolderPathProvider));
    ref.read(messagesProvider.notifier).removeItems(keys);
    ref.read(selectedMessageProvider.notifier).state = null;
  } catch (_) {}
}

void stepMessage(WidgetRef ref, int delta) {
  final list = ref.read(visibleMessagesProvider);
  if (list.isEmpty) return;
  final cur = currentMessage(ref);
  var i = cur == null ? -1 : list.indexWhere((e) => msgKey(e) == msgKey(cur));
  i = (i + delta).clamp(0, list.length - 1);
  final m = list[i];
  ref.read(selectedMessageProvider.notifier).state = m;
  if (!m.isSeen) ref.read(messagesProvider.notifier).markSeenBulk({msgKey(m)}, true);
}

Map<ShortcutActivator, VoidCallback> globalKeys(BuildContext context, WidgetRef ref) {
  void open(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
  return <ShortcutActivator, VoidCallback>{
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyN): () => open(const ComposeScreen()),
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyR): () {
      final m = currentMessage(ref); if (m != null) replyTo(context, ref, m);
    },
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.shift, LogicalKeyboardKey.keyR): () {
      final m = currentMessage(ref); if (m != null) replyTo(context, ref, m, all: true);
    },
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyL): () {
      final m = currentMessage(ref); if (m != null) replyTo(context, ref, m, forward: true);
    },
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.shift, LogicalKeyboardKey.keyK): () =>
        ref.read(filterFocusProvider).requestFocus(),
    const SingleActivator(LogicalKeyboardKey.f5): () => ref.read(messagesProvider.notifier).refresh(),
    const SingleActivator(LogicalKeyboardKey.f1): () => showShortcuts(context),
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyK): () => showCommandPalette(context, ref),
    LogicalKeySet(LogicalKeyboardKey.shift, LogicalKeyboardKey.slash): () => showShortcuts(context),
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyF): () =>
        ref.read(filterFocusProvider).requestFocus(),
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.shift, LogicalKeyboardKey.keyF): () =>
        open(const SearchScreen()),
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit1): () {
      ref.read(unifiedProvider.notifier).state = true;
      ref.read(unreadOnlyProvider.notifier).state = false;
      ref.read(starredOnlyProvider.notifier).state = false;
      ref.read(todayOnlyProvider.notifier).state = false;
    },
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit2): () {
      ref.read(unifiedProvider.notifier).state = true;
      ref.read(unreadOnlyProvider.notifier).state = true;
    },
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit3): () {
      ref.read(unifiedProvider.notifier).state = true;
      ref.read(starredOnlyProvider.notifier).state = true;
    },
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.digit4): () {
      ref.read(unifiedProvider.notifier).state = true;
      ref.read(todayOnlyProvider.notifier).state = true;
    },
    const SingleActivator(LogicalKeyboardKey.escape): () =>
        ref.read(selectedMessageProvider.notifier).state = null,
  };
}

void stepUnread(WidgetRef ref) {
  final list = ref.read(visibleMessagesProvider);
  if (list.isEmpty) return;
  final cur = currentMessage(ref);
  final start = cur == null ? -1 : list.indexWhere((e) => msgKey(e) == msgKey(cur));
  for (var k = 1; k <= list.length; k++) {
    final i = (start + k) % list.length;
    if (!list[i].isSeen) {
      ref.read(selectedMessageProvider.notifier).state = list[i];
      ref.read(messagesProvider.notifier).markSeenBulk({msgKey(list[i])}, true);
      return;
    }
  }
}
