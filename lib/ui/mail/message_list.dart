import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../../providers/mail_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/ui_providers.dart';
import '../../providers/outbox_providers.dart';
import '../../providers/progress_providers.dart';
import '../../providers/snooze_providers.dart';
import '../components/command_palette.dart';
import '../../providers/sender_policy_providers.dart';
import '../../providers/labels_providers.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/caldav_providers.dart';
import '../../services/mail_hub.dart';
import '../../services/mail_dates.dart';
import '../../services/rules_engine.dart';
import '../../services/cloud_autosync.dart';
import '../../services/desktop_notifier.dart';
import '../tb_theme.dart';
import '../components/folder_labels.dart';
import '../components/ui_helpers.dart';
import '../components/mail_rows.dart';
import 'mail_hotkeys.dart';
import 'snooze_actions.dart';
import '../screens/message_view_screen.dart';
import '../screens/thread_screen.dart';

class MessageList extends ConsumerStatefulWidget {
  const MessageList({super.key});
  @override
  ConsumerState<MessageList> createState() => MessageListState();
}

class MessageListState extends ConsumerState<MessageList> {
  Timer? _timer;
  int _tick = 0;
  final Set<String> _reminded = {};
  final Map<String, Timer> _undoTimers = {};

  @override
  void initState() {
    super.initState();
    Future.microtask(_syncTimer);
    Future.microtask(() async {
      if (!mounted) return;
      final pr = ref.read(progressProvider.notifier);
      final accs = ref.read(accountsProvider);
      pr.begin('Подключение к почтовым ящикам', total: accs.isEmpty ? 1 : accs.length);
      await ref.read(hubProvider).sync(accs,
          primary: ref.read(mailServiceProvider),
          currentId: ref.read(currentAccountProvider)?.id,
          onProgress: (label, d, t) => pr.set(t == 0 ? 1 : d / t, label));
      pr.finish('Готово');
      if (mounted) ref.read(hubRevisionProvider.notifier).state++;
      if (mounted) ref.read(lastSyncProvider.notifier).state = DateTime.now();
      await CloudAutoSync.pull(ref);
      if (ref.read(caldavAutoProvider)) {
        await CalDavSync.syncAll(ref);
        await CalDavSync.harvestMail(ref);
      }
      final n = await ref.read(outboxProvider.notifier).flush(ref);
      if (n > 0 && mounted) toast(context, 'Отправлено из исходящих: $n');
    });
  }

  void _syncTimer() {
    if (!mounted) return;
    final sec = ref.read(settingsProvider).pollSeconds;
    _timer?.cancel();
    if (sec <= 0) return;
    _timer = Timer.periodic(Duration(seconds: sec), (_) async {
      _tick++;
      if (_tick % 5 == 0) { await CloudAutoSync.syncNow(ref); }
      if (_tick % 5 == 0 && ref.read(caldavAutoProvider)) {
        await CalDavSync.syncAll(ref);
        await CalDavSync.harvestMail(ref);
      }
      final sent = await ref.read(outboxProvider.notifier).flush(ref);
      if (sent > 0 && mounted) toast(context, 'Отправлено из исходящих: $sent');
      final folder = ref.read(selectedFolderPathProvider);
      final isInbox = folder == null || folder.toUpperCase() == 'INBOX';
      final notifier = ref.read(messagesProvider.notifier);
      final before = ref.read(messagesProvider).items.map(msgKey).toSet();
      for (final e in ref.read(calEventsProvider)) {
        if (e.reminderMinutes < 0) continue;
        final fire = e.start.subtract(Duration(minutes: e.reminderMinutes));
        final delta = DateTime.now().difference(fire);
        if (delta.inSeconds >= 0 && delta.inMinutes < 2 && !_reminded.contains(e.id)) {
          _reminded.add(e.id);
          await DesktopNotifier.send('Скоро: ${e.title}',
              '${e.start.hour.toString().padLeft(2, '0')}:${e.start.minute.toString().padLeft(2, '0')}'
              '${e.location.isEmpty ? "" : " · ${e.location}"}');
        }
      }
      final due = await ref.read(snoozeProvider.notifier).collectDue();
      if (due.isNotEmpty && mounted) {
        toast(context, 'Вернулись отложенные: ${due.length}');
        ref.read(messagesProvider.notifier).refresh();
      }
      if (mounted) ref.read(lastSyncProvider.notifier).state = DateTime.now();
      if (ref.read(settingsProvider).screenNewSenders) {
        await ref.read(senderPolicyProvider.notifier).screen(
            ref.read(messagesProvider).items.map((m) => senderOf(m)?.email ?? ''));
      }
      final beforeNew = ref.read(messagesProvider).newCount;
      await notifier.checkForNew();
      final afterNew = ref.read(messagesProvider).newCount;
      final vipOnly = ref.read(settingsProvider).notifyVipOnly;
      final vipSet = ref.read(senderPolicyProvider).vip;
      final notifyAllowed = !vipOnly ||
          ref.read(messagesProvider).items.take(5).any((m) => vipSet.contains((senderOf(m)?.email ?? '').toLowerCase()));
      if (afterNew > beforeNew && ref.read(settingsProvider).notifyNewMail && notifyAllowed) {
        final preview = ref.read(messagesProvider).items.take(3).map(subjectOf).join('\n');
        await DesktopNotifier.newMail(afterNew - beforeNew, preview);
      }
      if (!mounted || !isInbox) return;
      final fresh = ref.read(messagesProvider).items.where((m) => !before.contains(msgKey(m))).toList();
      if (fresh.isEmpty) return;
      final n = await RulesEngine.apply(ref, fresh, folderPath: folder);
      if (n > 0 && mounted) toast(context, 'Правила применены: $n');
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final t in _undoTimers.values) { t.cancel(); }
    super.dispose();
  }

  void _toggle(MimeMessage m) {
    final ids = {...ref.read(selectedIdsProvider)};
    final k = msgKey(m);
    ids.contains(k) ? ids.remove(k) : ids.add(k);
    ref.read(selectedIdsProvider.notifier).state = ids;
    ref.read(selectionModeProvider.notifier).state = ids.isNotEmpty;
  }

  List<MimeMessage> _selected() {
    final ids = ref.read(selectedIdsProvider);
    return ref.read(messagesProvider).items.where((m) => ids.contains(msgKey(m))).toList();
  }

  Future<void> _run(VoidCallback done, Future<void> Function() task, String ok) async {
    ref.read(bulkBusyProvider.notifier).state = true;
    try {
      await task(); done();
      if (mounted && ok.isNotEmpty) toast(context, ok);
    } catch (e) {
      if (mounted) toast(context, 'Ошибка: $e');
    } finally {
      ref.read(bulkBusyProvider.notifier).state = false;
    }
  }

  Future<void> _seen(List<MimeMessage> msgs, bool seen) async {
    if (msgs.isEmpty) return;
    final keys = msgs.map(msgKey).toSet();
    await _run(() {
      ref.read(messagesProvider.notifier).markSeenBulk(keys, seen);
      exitSelection(ref);
    }, () => ref.read(hubProvider).setSeenBulk(msgs, seen, folderPath: ref.read(selectedFolderPathProvider)), '');
  }

  Future<void> _flag(List<MimeMessage> msgs, bool flag) async {
    if (msgs.isEmpty) return;
    final keys = msgs.map(msgKey).toSet();
    await _run(() {
      ref.read(messagesProvider.notifier).markFlaggedBulk(keys, flag);
      exitSelection(ref);
    }, () => ref.read(hubProvider).setFlaggedBulk(msgs, flag, folderPath: ref.read(selectedFolderPathProvider)), '');
  }

Future<void> _delete(List<MimeMessage> msgs, {bool confirm = false}) async {
    if (msgs.isEmpty) return;
    final keys = msgs.map(msgKey).toSet();
    final id = keys.join(',');
    final folder = ref.read(selectedFolderPathProvider);
    ref.read(hiddenKeysProvider.notifier).state = {...ref.read(hiddenKeysProvider), ...keys};
    final open = ref.read(selectedMessageProvider);
    if (open != null && keys.contains(msgKey(open))) ref.read(selectedMessageProvider.notifier).state = null;
    exitSelection(ref);

    void restore() {
      _undoTimers.remove(id)?.cancel();
      final h = {...ref.read(hiddenKeysProvider)}..removeAll(keys);
      ref.read(hiddenKeysProvider.notifier).state = h;
    }

    _undoTimers[id]?.cancel();
    _undoTimers[id] = Timer(const Duration(seconds: 7), () async {
      _undoTimers.remove(id);
      if (!mounted) return;
      try {
        await ref.read(hubProvider).removeBulk(msgs, folderPath: folder);
        ref.read(messagesProvider.notifier).removeItems(keys);
      } catch (e) {
        if (mounted) toast(context, 'Ошибка удаления: $e');
      }
      restore();
    });

    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      duration: const Duration(seconds: 7),
      content: Text(msgs.length == 1 ? 'Сообщение удалено' : 'Удалено сообщений: ${msgs.length}'),
      action: SnackBarAction(label: 'ОТМЕНИТЬ', onPressed: () {
        restore();
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        toast(context, 'Удаление отменено');
      }),
    ));
  }

  Future<void> _move(List<MimeMessage> msgs) async {
    if (msgs.isEmpty) return;
    final folder = ref.read(selectedFolderPathProvider);
    final folders = ref.read(foldersProvider).asData?.value ?? const <Mailbox>[];
    final target = await showDialog<Mailbox>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Переместить в папку'),
        children: folders.where((f) => f.path != folder)
            .map((f) => SimpleDialogOption(onPressed: () => Navigator.pop(ctx, f), child: Text(folderLabel(f.path))))
            .toList(),
      ),
    );
    if (target == null) return;
    final keys = msgs.map(msgKey).toSet();
    await _run(() {
      ref.read(messagesProvider.notifier).removeItems(keys);
      ref.read(selectedMessageProvider.notifier).state = null;
      exitSelection(ref);
    }, () => ref.read(hubProvider).moveBulk(msgs, target, folderPath: folder), 'Перемещено: ${msgs.length}');
  }


  Future<void> _archive(List<MimeMessage> m) => moveToKind(ref, m, 'arch');
  Future<void> _junk(List<MimeMessage> m) => moveToKind(ref, m, 'junk');

  Future<void> _contextMenu(MimeMessage m, Offset pos) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final v = await showMenu<String>(
      context: context,
      color: Tb.surface(context),
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, overlay.size.width - pos.dx, overlay.size.height - pos.dy),
      items: [
        const PopupMenuItem(value: 'reply', child: Text('Ответить')),
        const PopupMenuItem(value: 'replyAll', child: Text('Ответить всем')),
        const PopupMenuItem(value: 'forward', child: Text('Переслать')),
        const PopupMenuDivider(),
        PopupMenuItem(value: 'seen', child: Text(m.isSeen ? 'Отметить непрочитанным' : 'Отметить прочитанным')),
        PopupMenuItem(value: 'star', child: Text(m.isFlagged ? 'Снять звезду' : 'Пометить звездой')),
        const PopupMenuItem(value: 'arch', child: Text('Архивировать')),
        const PopupMenuItem(value: 'junk', child: Text('Спам')),
        const PopupMenuItem(value: 'move', child: Text('Переместить в папку…')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'snooze', child: Text('Отложить…')),
        const PopupMenuItem(value: 'labels', child: Text('Метки…')),
        const PopupMenuItem(value: 'vip', child: Text('VIP-отправитель')),
        const PopupMenuItem(value: 'block', child: Text('Заблокировать отправителя')),
        const PopupMenuItem(value: 'del', child: Text('Удалить')),
      ],
    );
    if (v == null || !mounted) return;
    switch (v) {
      case 'reply': await replyTo(context, ref, m); break;
      case 'replyAll': await replyTo(context, ref, m, all: true); break;
      case 'forward': await replyTo(context, ref, m, forward: true); break;
      case 'seen': await _seen([m], !m.isSeen); break;
      case 'star': await _flag([m], !m.isFlagged); break;
      case 'arch': await _archive([m]); break;
      case 'junk': await _junk([m]); break;
      case 'move': await _move([m]); break;
      case 'snooze': await snoozeMessage(context, ref, m, folder: ref.read(selectedFolderPathProvider)); break;
      case 'labels': await _labelSheet(m); break;
      case 'vip':
        await ref.read(senderPolicyProvider.notifier).vip(senderOf(m)?.email ?? '', true);
        if (mounted) toast(context, 'Отправитель помечен как VIP');
        break;
      case 'block':
        await ref.read(senderPolicyProvider.notifier).block(senderOf(m)?.email ?? '');
        if (mounted) toast(context, 'Отправитель заблокирован');
        break;
      case 'del': await _delete([m]); break;
    }
  }

  Future<void> _labelSheet(MimeMessage m) async {
    final labels = ref.read(labelsProvider);
    final key = msgKey(m);
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Consumer(builder: (ctx, r, _) {
          final map = r.watch(labelMapProvider);
          final mine = map[key] ?? const <String>[];
          return ListView(shrinkWrap: true, children: [
            const Padding(padding: EdgeInsets.all(14), child: Text('Метки письма', style: TextStyle(fontWeight: FontWeight.bold))),
            for (final l in labels)
              CheckboxListTile(
                dense: true,
                value: mine.contains(l.id),
                activeColor: Color(l.color),
                title: Text(l.name),
                secondary: Container(width: 12, height: 12, decoration: BoxDecoration(color: Color(l.color), shape: BoxShape.circle)),
                onChanged: (_) => r.read(labelMapProvider.notifier).toggle(key, l.id),
              ),
            const SizedBox(height: 8),
          ]);
        }),
      ),
    );
  }

  Map<ShortcutActivator, VoidCallback> _listKeys() {
    MimeMessage? cur() => currentMessage(ref);
    return <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.delete): () { final m = cur(); if (m != null) _delete([m]); },
      const SingleActivator(LogicalKeyboardKey.keyM): () { final m = cur(); if (m != null) _seen([m], !m.isSeen); },
      const SingleActivator(LogicalKeyboardKey.keyS): () { final m = cur(); if (m != null) _flag([m], !m.isFlagged); },
      const SingleActivator(LogicalKeyboardKey.keyA): () { final m = cur(); if (m != null) _archive([m]); },
      const SingleActivator(LogicalKeyboardKey.keyJ): () { final m = cur(); if (m != null) _junk([m]); },
      const SingleActivator(LogicalKeyboardKey.space): () => stepUnread(ref),
      const SingleActivator(LogicalKeyboardKey.keyL): () { final m = currentMessage(ref); if (m != null) _labelSheet(m); },
      const SingleActivator(LogicalKeyboardKey.keyF): () => stepMessage(ref, 1),
      const SingleActivator(LogicalKeyboardKey.keyB): () => stepMessage(ref, -1),
      const SingleActivator(LogicalKeyboardKey.escape): () => exitSelection(ref),
    };
  }

  void _openMessage(MimeMessage m, String? folder) {
    if (!m.isSeen) ref.read(messagesProvider.notifier).markSeenBulk({msgKey(m)}, true);
    final wide = MediaQuery.of(context).size.width >= 1000;
    final layout = ref.read(settingsProvider).layoutMode;
    if (wide && layout != 'list') {
      ref.read(listFocusProvider).requestFocus();
      ref.read(selectedMessageProvider.notifier).state = m;
    } else {
      Navigator.push(context, MaterialPageRoute(builder: (_) => MessageViewScreen(message: m, folderPath: folder)));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(settingsProvider.select((s) => s.pollSeconds), (_, __) => _syncTimer());
    ref.listen(accountsProvider, (_, __) async {
      await ref.read(hubProvider).sync(ref.read(accountsProvider),
          primary: ref.read(mailServiceProvider), currentId: ref.read(currentAccountProvider)?.id);
      if (mounted) ref.read(hubRevisionProvider.notifier).state++;
      CloudAutoSync.schedule(ref);
    });

    final state = ref.watch(messagesProvider);
    final visible = ref.watch(visibleMessagesProvider);
    final threads = ref.watch(threadsProvider);
    final threadsOn = ref.watch(settingsProvider.select((s) => s.groupByThread));
    final grouped = ref.watch(settingsProvider.select((s) => s.sortField)) == 'date';
    final rows = buildRows(visible, grouped && !threadsOn);
    final folder = ref.watch(selectedFolderPathProvider);
    final selection = ref.watch(selectionModeProvider);
    final ids = ref.watch(selectedIdsProvider);
    final busy = ref.watch(bulkBusyProvider);
    final unreadOnly = ref.watch(unreadOnlyProvider);
    final starredOnly = ref.watch(starredOnlyProvider);
    final answeredOnly = ref.watch(answeredOnlyProvider);
    final unified = ref.watch(unifiedProvider);
    final accs = ref.watch(accountsProvider);
    final notifier = ref.read(messagesProvider.notifier);
    final opened = ref.watch(selectedMessageProvider);
    final wide = MediaQuery.of(context).size.width >= 1000;

    String accLabel(MimeMessage m) {
      final id = accountOf(m);
      for (final a in accs) { if (a.id == id) return a.email; }
      return '';
    }

    Widget qf(String label, IconData icon, bool on, ValueChanged<bool> set) => Padding(
          padding: const EdgeInsets.only(right: 4),
          child: InkWell(
            onTap: () => set(!on),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: on ? Tb.accent(context).withValues(alpha: .16) : Colors.transparent,
                border: Border.all(color: on ? Tb.accent(context) : Tb.border(context)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(children: [
                Icon(icon, size: 13, color: on ? Tb.accent(context) : Tb.muted(context)),
                const SizedBox(width: 5),
                Text(label, style: TextStyle(fontSize: 11.5, color: on ? Tb.accent(context) : Tb.text(context))),
              ]),
            ),
          ),
        );

    Widget card(MimeMessage m) {
      final from = senderOf(m);
      final who = from?.personalName?.isNotEmpty == true ? from!.personalName! : (from?.email ?? 'Неизвестно');
      final k = msgKey(m);
      final sel = selection ? ids.contains(k) : (opened != null && msgKey(opened) == k);
      final unread = !m.isSeen;
      final fg = sel ? Colors.white : Tb.text(context);
      final sub = sel ? Colors.white70 : Tb.muted(context);
      return InkWell(
        onTap: () => selection ? _toggle(m) : _openMessage(m, folder),
        onLongPress: () => _toggle(m),
        onDoubleTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MessageViewScreen(message: m, folderPath: folder))),
        onSecondaryTapDown: (d) => _contextMenu(m, d.globalPosition),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          padding: const EdgeInsets.fromLTRB(8, 7, 6, 7),
          decoration: BoxDecoration(
            color: sel ? Tb.accent(context) : Tb.surface(context),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: sel ? Tb.accent(context) : Tb.border(context)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (selection)
              Padding(
                padding: const EdgeInsets.only(right: 6, top: 2),
                child: SizedBox(
                  width: 18, height: 18,
                  child: Checkbox(value: ids.contains(k), onChanged: (_) => _toggle(m)),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 7, top: 4),
                child: Container(
                  width: 8, height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: unread ? (sel ? Colors.white : Tb.accent(context)) : Colors.transparent,
                    border: Border.all(color: unread ? Colors.transparent : Tb.border(context)),
                  ),
                ),
              ),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(who,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, fontWeight: unread ? FontWeight.w700 : FontWeight.w500, color: fg)),
                  ),
                  if (m.isAnswered) Padding(padding: const EdgeInsets.only(left: 4), child: Icon(Icons.reply, size: 12, color: sub)),
                  if (m.isFlagged) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.star, size: 13, color: Tb.star)),
                  const SizedBox(width: 6),
                  Text(dateTextOf(m), style: TextStyle(fontSize: 11, color: sub)),
                ]),
                const SizedBox(height: 2),
                Text(subjectOf(m),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: fg, fontWeight: unread ? FontWeight.w600 : FontWeight.normal)),
                if (unified)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(accLabel(m), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10.5, color: sub)),
                  ),
              ]),
            ),
            const SizedBox(width: 4),
            Column(children: [
              InkWell(
                onTap: busy ? null : () => _seen([m], m.isSeen ? false : true),
                child: Icon(m.isSeen ? Icons.mark_email_unread_outlined : Icons.mark_email_read_outlined,
                    size: 15, color: sel ? Colors.white70 : Tb.muted(context)),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: busy ? null : () => _delete([m]),
                child: Icon(Icons.delete_outline, size: 15, color: sel ? Colors.white70 : Tb.danger),
              ),
            ]),
          ]),
        ),
      );
    }

    Widget body;
    if (state.loading && state.items.isEmpty && state.cached.isEmpty) {
      body = const Center(child: CircularProgressIndicator(strokeWidth: 2));
    } else if (state.items.isNotEmpty && threadsOn) {
      body = RefreshIndicator(
        onRefresh: notifier.refresh,
        child: ListView.builder(
          padding: const EdgeInsets.only(top: 4, bottom: 80),
          itemCount: threads.length + (state.hasMore ? 1 : 0),
          itemBuilder: (c, i) {
            if (i >= threads.length) {
              return Padding(
                padding: const EdgeInsets.all(14),
                child: Center(
                  child: state.loadingMore
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : TextButton.icon(onPressed: notifier.loadMore, icon: const Icon(Icons.expand_more, size: 16), label: const Text('Загрузить ещё')),
                ),
              );
            }
            final t = threads[i];
            final from = senderOf(t.latest);
            final who = from?.personalName?.isNotEmpty == true ? from!.personalName! : (from?.email ?? '?');
            return InkWell(
              onTap: () {
                final keys = t.messages.where((e) => !e.isSeen).map(msgKey).toSet();
                if (keys.isNotEmpty) {
                  ref.read(messagesProvider.notifier).markSeenBulk(keys, true);
                  ref.read(hubProvider).setSeenBulk(t.messages, true, folderPath: folder).catchError((_) {});
                }
                Navigator.push(context, MaterialPageRoute(builder: (_) => ThreadScreen(thread: t, folderPath: folder)));
              },
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Tb.surface(context),
                  border: Border.all(color: Tb.border(context)),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(children: [
                  Icon(Icons.forum_outlined, size: 15, color: Tb.muted(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, fontWeight: t.unread > 0 ? FontWeight.w700 : FontWeight.w500)),
                      Text('$who · ${t.messages.length} писем · ${dateTextOf(t.latest)}',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                    ]),
                  ),
                  if (t.unread > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: Tb.accent(context), borderRadius: BorderRadius.circular(9)),
                      child: Text('${t.unread}', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                    ),
                ]),
              ),
            );
          },
        ),
      );
    } else if (state.items.isNotEmpty) {
      body = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels >= n.metrics.maxScrollExtent - 300) notifier.loadMore();
          return false;
        },
        child: RefreshIndicator(
          onRefresh: notifier.refresh,
          child: ListView.builder(
            padding: const EdgeInsets.only(top: 4, bottom: 80),
            itemCount: rows.length + (state.hasMore ? 1 : 0),
            itemBuilder: (c, i) {
              if (i >= rows.length) {
                return Padding(
                  padding: const EdgeInsets.all(14),
                  child: Center(
                    child: state.loadingMore
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : TextButton.icon(onPressed: notifier.loadMore, icon: const Icon(Icons.expand_more, size: 16), label: const Text('Загрузить ещё')),
                  ),
                );
              }
              final row = rows[i];
              if (row.header != null) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                  child: Text(row.header!,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: .5, color: Tb.muted(context))),
                );
              }
              final m = row.mail!;
              if (wide) {
                return Draggable<MimeMessage>(
                  data: m,
                  dragAnchorStrategy: pointerDragAnchorStrategy,
                  feedback: Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: Tb.accent(context),
                        borderRadius: BorderRadius.circular(4),
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .3), blurRadius: 10)],
                      ),
                      child: Text(
                        subjectOf(m),
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ),
                  childWhenDragging: Opacity(opacity: .35, child: card(m)),
                  child: card(m),
                );
              }
              return Dismissible(
                key: ValueKey('sw-${msgKey(m)}'),
                direction: DismissDirection.horizontal,
                confirmDismiss: (dir) async {
                  if (dir == DismissDirection.endToStart) { await _delete([m]); } else { await _seen([m], !m.isSeen); }
                  return false;
                },
                background: Container(color: Tb.danger, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 18), child: const Icon(Icons.delete_outline, color: Colors.white)),
                secondaryBackground: Container(color: Tb.accent(context), alignment: Alignment.centerLeft, padding: const EdgeInsets.only(left: 18), child: const Icon(Icons.mark_email_read_outlined, color: Colors.white)),
                child: card(m),
              );
            },
          ),
        ),
      );
    } else if (state.cached.isNotEmpty) {
      final cached = [...state.cached]..sort((a, b) {
        final da = MailDates.parseAny(a.date), db = MailDates.parseAny(b.date);
        if (da == null) return 1;
        if (db == null) return -1;
        return db.compareTo(da);
      });
      body = ListView.builder(
        padding: const EdgeInsets.only(top: 4, bottom: 80),
        itemCount: cached.length,
        itemBuilder: (c, i) {
          final e = cached[i];
          return InkWell(
            onTap: () {
              final m = MimeMessage();
              m.uid = e.uid;
              if (e.account.isNotEmpty) tagAccount(m, e.account);
              Navigator.push(context, MaterialPageRoute(builder: (_) => MessageViewScreen(message: m, folderPath: folder, titleOverride: e.subject)));
            },
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: Tb.surface(context), border: Border.all(color: Tb.border(context)), borderRadius: BorderRadius.circular(4)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(e.fromName.isEmpty ? e.fromEmail : e.fromName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                Text(e.subject, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                Text(MailDates.fmt(e.date), style: TextStyle(fontSize: 10.5, color: Tb.muted(context))),
              ]),
            ),
          );
        },
      );
    } else if (state.error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.cloud_off, color: Tb.muted(context), size: 34),
            const SizedBox(height: 10),
            Text(state.error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            FilledButton(onPressed: notifier.refresh, child: const Text('Повторить')),
          ]),
        ),
      );
    } else {
      body = Center(child: Text('Нет сообщений', style: TextStyle(color: Tb.muted(context))));
    }

    return Container(
      color: Tb.bg(context),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
          color: Tb.pane(context),
          child: Column(children: [
            TextField(
              focusNode: ref.watch(filterFocusProvider),
              decoration: const InputDecoration(hintText: 'Фильтровать эти сообщения', prefixIcon: Icon(Icons.filter_alt_outlined, size: 16), prefixIconConstraints: BoxConstraints(minWidth: 30, minHeight: 24)),
              onChanged: (v) => ref.read(searchQueryProvider.notifier).state = v,
            ),
            const SizedBox(height: 6),
            SizedBox(
              height: 26,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                qf('Непрочитанные', Icons.mark_email_unread_outlined, unreadOnly, (v) => ref.read(unreadOnlyProvider.notifier).state = v),
                qf('Со звездой', Icons.star_outline, starredOnly, (v) => ref.read(starredOnlyProvider.notifier).state = v),
                qf('Отвеченные', Icons.reply_outlined, answeredOnly, (v) => ref.read(answeredOnlyProvider.notifier).state = v),
              ]),
            ),
          ]),
        ),
        if (selection)
          Container(
            height: 34,
            color: Tb.accent(context).withValues(alpha: .12),
            child: Row(children: [
              IconButton(iconSize: 16, icon: const Icon(Icons.close), onPressed: () => exitSelection(ref)),
              Text('Выбрано: ${ids.length}', style: const TextStyle(fontSize: 12)),
              const Spacer(),
              if (busy)
                const Padding(padding: EdgeInsets.all(9), child: SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2)))
              else ...[
                IconButton(tooltip: 'Прочитано', iconSize: 16, icon: const Icon(Icons.mark_email_read_outlined), onPressed: () => _seen(_selected(), true)),
                IconButton(tooltip: 'Непрочитано', iconSize: 16, icon: const Icon(Icons.mark_email_unread_outlined), onPressed: () => _seen(_selected(), false)),
                IconButton(tooltip: 'Звезда', iconSize: 16, icon: const Icon(Icons.star_outline), onPressed: () => _flag(_selected(), true)),
                IconButton(tooltip: 'Переместить', iconSize: 16, icon: const Icon(Icons.drive_file_move_outline), onPressed: () => _move(_selected())),
                IconButton(tooltip: 'Удалить', iconSize: 16, color: Tb.danger, icon: const Icon(Icons.delete_outline), onPressed: () => _delete(_selected(), confirm: true)),
              ],
              const SizedBox(width: 4),
            ]),
          ),
        if (state.loading) const LinearProgressIndicator(minHeight: 2),
        if (state.newCount > 0)
          Container(
            color: Tb.accent(context).withValues(alpha: .14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Row(children: [
              Icon(Icons.fiber_new, size: 16, color: Tb.accent(context)),
              const SizedBox(width: 6),
              Expanded(child: Text('Новых сообщений: ${state.newCount}', style: const TextStyle(fontSize: 12))),
              InkWell(onTap: notifier.clearNew, child: const Icon(Icons.close, size: 14)),
            ]),
          ),
        Expanded(
          child: CallbackShortcuts(
            bindings: _listKeys(),
            child: Focus(focusNode: ref.watch(listFocusProvider), child: Scrollbar(child: body)),
          ),
        ),
      ]),
    );
  }
}
