import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../../models/account.dart';
import '../../providers/mail_providers.dart';
import '../../providers/snooze_providers.dart';
import '../tb_theme.dart';
import 'folder_labels.dart';
import 'ui_helpers.dart';
import '../screens/add_account_screen.dart';
import '../screens/compose_screen.dart';

class FolderPane extends ConsumerWidget {
  const FolderPane({super.key});

  Future<void> _switch(BuildContext context, WidgetRef ref, NexusMailAccount a) async {
    final svc = ref.read(mailServiceProvider);
    try {
      await svc.disconnect();
      await svc.connect(a);
      ref.read(currentAccountProvider.notifier).state = a;
      ref.read(unifiedProvider.notifier).state = false;
      ref.read(selectedFolderPathProvider.notifier).state = null;
      ref.read(selectedMessageProvider.notifier).state = null;
      exitSelection(ref);
      ref.invalidate(foldersProvider);
      await ref.read(hubProvider).sync(ref.read(accountsProvider), primary: svc, currentId: a.id);
      if (!context.mounted) return;
      ref.read(hubRevisionProvider.notifier).state++;
    } catch (e) {
      if (context.mounted) toast(context, 'Ошибка: $e');
    }
  }

  Future<void> _createFolder(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новая папка'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'Название')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Создать')),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    try {
      await ref.read(mailServiceProvider).createFolder(name);
      ref.invalidate(foldersProvider);
      if (context.mounted) toast(context, 'Папка «$name» создана');
    } catch (e) {
      if (context.mounted) toast(context, 'Ошибка: $e');
    }
  }

  Future<void> _folderMenu(BuildContext context, WidgetRef ref, Mailbox f, Offset pos) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final v = await showMenu<String>(
      context: context,
      color: Tb.surface(context),
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, overlay.size.width - pos.dx, overlay.size.height - pos.dy),
      items: const [
        PopupMenuItem(value: 'open', child: Text('Открыть')),
        PopupMenuItem(value: 'read', child: Text('Отметить всё прочитанным')),
        PopupMenuItem(value: 'empty', child: Text('Очистить папку')),
        PopupMenuDivider(),
        PopupMenuItem(value: 'new', child: Text('Создать папку…')),
        PopupMenuItem(value: 'del', child: Text('Удалить папку…')),
      ],
    );
    if (v == null || !context.mounted) return;
    if (v == 'open') {
      ref.read(unifiedProvider.notifier).state = false;
      ref.read(selectedFolderPathProvider.notifier).state = f.path;
      ref.read(selectedMessageProvider.notifier).state = null;
      return;
    }
    if (v == 'new') { await _createFolder(context, ref); return; }
    if (v == 'del') { await _deleteFolder(context, ref, f); return; }
    try {
      final list = await ref.read(mailServiceProvider).fetchPage(folderPath: f.path, page: 1, pageSize: 200);
      if (v == 'read') {
        final un = list.where((e) => !e.isSeen).toList();
        if (un.isEmpty) { if (context.mounted) toast(context, 'Непрочитанных нет'); return; }
        await ref.read(hubProvider).setSeenBulk(un, true, folderPath: f.path);
        if (context.mounted) toast(context, 'Отмечено прочитанными: ${un.length}');
      }
      if (v == 'empty') {
        if (list.isEmpty) { if (context.mounted) toast(context, 'Папка пуста'); return; }
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Очистить папку?'),
            content: Text('Будет безвозвратно удалено писем: ${list.length}'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
            ],
          ),
        );
        if (ok != true) return;
        await ref.read(hubProvider).purgeBulk(list, folderPath: f.path);
        if (context.mounted) toast(context, 'Папка очищена');
      }
      ref.read(messagesProvider.notifier).refresh();
    } catch (e) {
      if (context.mounted) toast(context, 'Ошибка: $e');
    }
  }

  Future<void> _deleteFolder(BuildContext context, WidgetRef ref, Mailbox f) async {
    if (isSystemFolder(f.path)) { toast(context, 'Системную папку удалить нельзя'); return; }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить папку?'),
        content: Text('«${folderLabel(f.path)}» и все письма в ней будут удалены.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(mailServiceProvider).deleteFolder(f);
      if (ref.read(selectedFolderPathProvider) == f.path) {
        ref.read(selectedFolderPathProvider.notifier).state = null;
      }
      ref.invalidate(foldersProvider);
      if (context.mounted) toast(context, 'Папка удалена');
    } catch (e) {
      if (context.mounted) toast(context, 'Ошибка: $e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final current = ref.watch(currentAccountProvider);
    final folders = ref.watch(foldersProvider);
    final selected = ref.watch(selectedFolderPathProvider);
    final unified = ref.watch(unifiedProvider);
    final unread = ref.watch(unreadCountProvider);
    final wide = MediaQuery.of(context).size.width >= 1000;

    void closeDrawer() { if (!wide) Navigator.pop(context); }
    void openFolder(String p) {
      ref.read(unifiedProvider.notifier).state = false;
      ref.read(selectedFolderPathProvider.notifier).state = p;
      ref.read(selectedMessageProvider.notifier).state = null;
      exitSelection(ref);
      closeDrawer();
    }

    Widget section(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: Text(t.toUpperCase(),
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: .6, color: Tb.muted(context))),
        );

    Widget tile(IconData icon, String label, bool on, VoidCallback tap, {int badge = 0, VoidCallback? long}) {
      return InkWell(
        onTap: tap,
        onLongPress: long,
        child: Container(
          height: 30,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: on ? Tb.accent(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(children: [
            Icon(icon, size: 16, color: on ? Colors.white : Tb.muted(context)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: on ? Colors.white : Tb.text(context),
                      fontWeight: badge > 0 ? FontWeight.w700 : FontWeight.normal)),
            ),
            if (badge > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: on ? Colors.white.withValues(alpha: .25) : Tb.accent(context),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text('$badge',
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
              ),
          ]),
        ),
      );
    }

    return Container(
      color: Tb.pane(context),
      child: SafeArea(
        right: false,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(children: [
              Icon(Icons.account_circle, size: 20, color: Tb.accent(context)),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: unified ? '__all__' : (accounts.any((a) => a.id == current?.id) ? current?.id : null),
                    icon: const Icon(Icons.expand_more, size: 16),
                    style: TextStyle(fontSize: 12.5, color: Tb.text(context)),
                    dropdownColor: Tb.surface(context),
                    items: [
                      const DropdownMenuItem(value: '__all__', child: Text('Все аккаунты')),
                      ...accounts.map((a) => DropdownMenuItem(value: a.id, child: Text(a.email, overflow: TextOverflow.ellipsis))),
                    ],
                    onChanged: (id) async {
                      if (id == null) return;
                      if (id == '__all__') {
                        ref.read(unifiedProvider.notifier).state = true;
                        ref.read(selectedFolderPathProvider.notifier).state = null;
                        ref.read(selectedMessageProvider.notifier).state = null;
                        exitSelection(ref);
                        closeDrawer();
                        return;
                      }
                      await _switch(context, ref, accounts.firstWhere((e) => e.id == id));
                    },
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Добавить аккаунт',
                iconSize: 16,
                icon: const Icon(Icons.add),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddAccountScreen())),
              ),
            ]),
          ),
          Divider(height: 1, color: Tb.border(context)),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
            child: SizedBox(
              width: double.infinity,
              height: 32,
              child: FilledButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ComposeScreen())),
                icon: const Icon(Icons.edit_outlined, size: 15),
                label: const Text('Написать'),
              ),
            ),
          ),
          section('Умные папки'),
          tile(Icons.mark_email_unread_outlined, 'Непрочитанные', ref.watch(unreadOnlyProvider), () {
            ref.read(unifiedProvider.notifier).state = true;
            ref.read(unreadOnlyProvider.notifier).state = !ref.read(unreadOnlyProvider);
            ref.read(todayOnlyProvider.notifier).state = false;
            closeDrawer();
          }),
          tile(Icons.star_outline, 'Со звездой', ref.watch(starredOnlyProvider), () {
            ref.read(unifiedProvider.notifier).state = true;
            ref.read(starredOnlyProvider.notifier).state = !ref.read(starredOnlyProvider);
            closeDrawer();
          }),
          tile(Icons.today_outlined, 'Сегодня', ref.watch(todayOnlyProvider), () {
            ref.read(unifiedProvider.notifier).state = true;
            ref.read(todayOnlyProvider.notifier).state = !ref.read(todayOnlyProvider);
            closeDrawer();
          }),
          Divider(height: 9, color: Tb.border(context)),
          section('Унифицированные папки'),
          tile(Icons.all_inbox, 'Все входящие', unified, () {
            ref.read(unifiedProvider.notifier).state = true;
            ref.read(selectedFolderPathProvider.notifier).state = null;
            ref.read(selectedMessageProvider.notifier).state = null;
            exitSelection(ref);
            closeDrawer();
          }, badge: unified ? unread : 0),
          Divider(height: 9, color: Tb.border(context)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Expanded(
                child: Text((current?.email ?? 'ПАПКИ').toUpperCase(),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: .6, color: Tb.muted(context))),
              ),
              InkWell(
                onTap: () => _createFolder(context, ref),
                child: Icon(Icons.create_new_folder_outlined, size: 15, color: Tb.muted(context)),
              ),
            ]),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: folders.when(
              loading: () => const Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
              error: (e, _) => Padding(padding: const EdgeInsets.all(12), child: Text('$e', style: const TextStyle(fontSize: 11))),
              data: (list) {
                bool isPrimary(String p) {
                  final l = p.toLowerCase();
                  return l == 'inbox' || l.contains('sent') || l.contains('draft') ||
                      l.contains('trash') || l.contains('deleted') || l.contains('junk') ||
                      l.contains('spam') || l.contains('arch');
                }

                final main = <Mailbox>[];
                final other = <Mailbox>[];
                final used = <String>{};
                for (final f in list) {
                  if (f.path.startsWith('[')) { other.add(f); continue; }
                  final lab = folderLabel(f.path);
                  if (isPrimary(f.path) && used.add(lab)) {
                    main.add(f);
                  } else {
                    other.add(f);
                  }
                }

Widget row(Mailbox f, {bool nested = false}) {
                  final on = !unified &&
                      ((selected == f.path) || (selected == null && f.path.toUpperCase() == 'INBOX'));
                  return DragTarget<MimeMessage>(
                    onWillAcceptWithDetails: (d) => f.path != ref.read(selectedFolderPathProvider),
                    onAcceptWithDetails: (d) async {
                      final ids = ref.read(selectedIdsProvider);
                      final all = ref.read(messagesProvider).items;
                      final msgs = ids.contains(msgKey(d.data))
                          ? all.where((e) => ids.contains(msgKey(e))).toList()
                          : <MimeMessage>[d.data];
                      try {
                        await ref.read(hubProvider).moveBulk(msgs, f,
                            folderPath: ref.read(selectedFolderPathProvider));
                        ref.read(messagesProvider.notifier).removeItems(msgs.map(msgKey).toSet());
                        exitSelection(ref);
                        if (context.mounted) {
                          toast(context, 'Перемещено в «${folderLabel(f.path)}»: ${msgs.length}');
                        }
                      } catch (e) {
                        if (context.mounted) toast(context, 'Ошибка: $e');
                      }
                    },
                    builder: (ctx, candidate, rejected) => Container(
                      decoration: BoxDecoration(
                        color: candidate.isEmpty
                            ? Colors.transparent
                            : Tb.accent(context).withValues(alpha: .18),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: GestureDetector(
                        onSecondaryTapDown: (d) => _folderMenu(context, ref, f, d.globalPosition),
                        child: Padding(
                          padding: EdgeInsets.only(left: nested ? 10 : 0),
                          child: tile(folderIcon(f.path), folderLabel(f.path), on,
                              () => openFolder(f.path), badge: on ? unread : 0),
                        ),
                      ),
                    ),
                  );
                }

                return Scrollbar(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 12),
                    children: [
                      ...main.map((f) => row(f)),
                      if (other.isNotEmpty)
                        Theme(
                          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                            childrenPadding: EdgeInsets.zero,
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            iconColor: Tb.muted(context),
                            collapsedIconColor: Tb.muted(context),
                            leading: Icon(Icons.folder_copy_outlined, size: 16, color: Tb.muted(context)),
                            title: Text('Прочие папки · ${other.length}',
                                style: TextStyle(fontSize: 12, color: Tb.muted(context))),
                            children: other.map((f) => row(f, nested: true)).toList(),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
