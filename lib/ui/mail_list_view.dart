import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../models/account.dart';
import '../providers/mail_providers.dart';
import '../providers/settings_providers.dart';
import '../services/rules_engine.dart';
import 'screens/add_account_screen.dart';
import 'screens/compose_screen.dart';
import 'screens/message_view_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/search_screen.dart';
import 'screens/accounts_screen.dart';
import 'screens/contacts_screen.dart';
import 'screens/outbox_screen.dart';
import 'screens/thread_screen.dart';

String folderLabel(String path) {
  var p = path;
  if (p.toUpperCase().startsWith('INBOX/')) p = p.substring(6);
  final l = p.toLowerCase();
  if (l == 'inbox') return 'Входящие';
  if (l.contains('sent') || l.contains('отправ')) return 'Отправленные';
  if (l.contains('draft') || l.contains('чернов')) return 'Черновики';
  if (l.contains('trash') || l.contains('deleted') || l.contains('корзин')) return 'Корзина';
  if (l.contains('junk') || l.contains('spam') || l.contains('спам')) return 'Спам';
  if (l == 'notes') return 'Заметки';
  if (l == 'social') return 'Соцсети';
  if (l == 'newsletters') return 'Рассылки';
  if (l == 'news') return 'Новости';
  if (l == 'receipts') return 'Чеки';
  return p;
}

IconData folderIcon(String path) {
  final l = path.toLowerCase();
  if (l == 'inbox') return Icons.inbox;
  if (l.contains('sent')) return Icons.send;
  if (l.contains('draft')) return Icons.drafts;
  if (l.contains('trash') || l.contains('deleted')) return Icons.delete;
  if (l.contains('junk') || l.contains('spam')) return Icons.report;
  if (l.contains('social')) return Icons.people;
  if (l.contains('news')) return Icons.newspaper;
  if (l.contains('receipt')) return Icons.receipt_long;
  return Icons.folder;
}

bool isSystemFolder(String path) {
  final l = path.toLowerCase();
  return l == 'inbox' ||
      l.contains('sent') ||
      l.contains('draft') ||
      l.contains('trash') ||
      l.contains('deleted') ||
      l.contains('junk') ||
      l.contains('spam');
}


class _Row {
  final String? header;
  final MimeMessage? mail;
  const _Row.header(String this.header) : mail = null;
  const _Row.mail(MimeMessage this.mail) : header = null;
}

const _months = [
  'января', 'февраля', 'марта', 'апреля', 'мая', 'июня',
  'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря'
];

String _groupLabel(DateTime? d) {
  if (d == null) return 'Без даты';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Сегодня';
  if (diff == 1) return 'Вчера';
  if (diff > 1 && diff < 7) return 'На этой неделе';
  if (d.year == now.year) return '${d.day} ${_months[d.month - 1]}';
  return '${d.day} ${_months[d.month - 1]} ${d.year}';
}

List<_Row> _buildRows(List<MimeMessage> list, bool grouped) {
  if (!grouped) return list.map((m) => _Row.mail(m)).toList();
  final out = <_Row>[];
  String? last;
  for (final m in list) {
    final h = _groupLabel(dateOf(m));
    if (h != last) {
      out.add(_Row.header(h));
      last = h;
    }
    out.add(_Row.mail(m));
  }
  return out;
}

const _senderPalette = <Color>[
  Color(0xFF2F6BFF), Color(0xFF00A6A6), Color(0xFF7C4DFF), Color(0xFF2E9E5B),
  Color(0xFFE8590C), Color(0xFFD6336C), Color(0xFF0EA5E9), Color(0xFFB45309),
];

Color senderColor(String seed) {
  var h = 0;
  for (final c in seed.codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return _senderPalette[h % _senderPalette.length];
}

Color? rowTint(MimeMessage m, ColorScheme cs, bool on) {
  if (!on) return null;
  if (!m.isSeen) return cs.primaryContainer.withValues(alpha: 0.35);
  if (m.isFlagged) return Colors.amber.withValues(alpha: 0.12);
  if (m.isAnswered) return Colors.green.withValues(alpha: 0.10);
  return null;
}

void _toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

void _exitSelection(WidgetRef ref) {
  ref.read(selectionModeProvider.notifier).state = false;
  ref.read(selectedIdsProvider.notifier).state = <String>{};
}

class AdaptiveMailList extends ConsumerWidget {
  const AdaptiveMailList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final version = ref.watch(appVersionProvider).asData?.value ?? '';
    final isWide = MediaQuery.of(context).size.width > 800;

    if (accounts.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text('NexusMail v$version'), centerTitle: true),
        body: Center(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(colors: [Color(0xFF2F6BFF), Color(0xFF00C2D1)]),
              ),
              child: const Icon(Icons.mail_outline, size: 56, color: Colors.white),
            ),
            const SizedBox(height: 20),
            const Text('Подключите первый почтовый ящик', style: TextStyle(fontSize: 18)),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddAccountScreen())),
              icon: const Icon(Icons.add),
              label: const Text('Добавить аккаунт'),
            ),
          ]),
        ),
      );
    }

    final path = ref.watch(selectedFolderPathProvider);
    final title = path == null ? 'Входящие' : folderLabel(path);
    final opened = ref.watch(selectedMessageProvider);

    final compose = FloatingActionButton.extended(
      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ComposeScreen())),
      icon: const Icon(Icons.edit),
      label: const Text('Написать'),
    );

    if (isWide) {
      return Scaffold(
        appBar: AppBar(
          title: Text('NexusMail v$version'),
          actions: [
            IconButton(
              tooltip: 'Поиск по всем письмам',
              icon: const Icon(Icons.manage_search),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen())),
            ),
            IconButton(
              tooltip: 'Обновить',
              icon: const Icon(Icons.refresh),
              onPressed: () => ref.read(messagesProvider.notifier).refresh(),
            ),
            IconButton(
              tooltip: 'Поиск по всем письмам',
              icon: const Icon(Icons.manage_search),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen())),
            ),
            IconButton(
              tooltip: 'Настройки',
              icon: const Icon(Icons.settings),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
            ),
          ],
        ),
        body: LayoutBuilder(
                    builder: (ctx, cons) {
                      final w = cons.maxWidth;
                      final side = w < 1100 ? 240.0 : 300.0;
                      final listW = (w * 0.34).clamp(320.0, 520.0).toDouble();
                      return Row(children: [
                        SizedBox(width: side, child: const ClipRect(child: _Sidebar())),
                        SizedBox(width: listW, child: ClipRect(child: _MessagesPane(width: listW))),
                        Expanded(
                          child: opened == null
                              ? const Center(
                                  child: Text('Выберите письмо для просмотра',
                                      style: TextStyle(color: Colors.grey)))
                              : MessageViewScreen(
                                  key: ValueKey(msgKey(opened)),
                                  message: opened,
                                  folderPath: path,
                                  embedded: true,
                                ),
                        ),
                      ]);
                    },
                  ),
        floatingActionButton: compose,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Text('v$version', style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ),
          ),
        ],
      ),
      drawer: const Drawer(child: _Sidebar()),
      body: const _MessagesPane(width: double.infinity),
      floatingActionButton: compose,
    );
  }
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar();

  Future<void> _switch(BuildContext context, WidgetRef ref, NexusMailAccount a) async {
    final service = ref.read(mailServiceProvider);
    try {
      await service.disconnect();
      await service.connect(a);
      ref.read(currentAccountProvider.notifier).state = a;
      ref.read(unifiedProvider.notifier).state = false;
      ref.read(selectedFolderPathProvider.notifier).state = null;
      ref.read(selectedMessageProvider.notifier).state = null;
      _exitSelection(ref);
      ref.invalidate(foldersProvider);
      await ref.read(hubProvider).sync(ref.read(accountsProvider),
          primary: service, currentId: a.id);
      ref.read(hubRevisionProvider.notifier).state++;
    } catch (e) {
      if (context.mounted) _toast(context, 'Ошибка: $e');
    }
  }

  Future<void> _createFolder(BuildContext context, WidgetRef ref) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Новая папка'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Название', border: OutlineInputBorder()),
        ),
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
      if (context.mounted) _toast(context, 'Папка «$name» создана');
    } catch (e) {
      if (context.mounted) _toast(context, 'Ошибка: $e');
    }
  }

  Future<void> _deleteFolder(BuildContext context, WidgetRef ref, Mailbox f) async {
    if (isSystemFolder(f.path)) {
      _toast(context, 'Системную папку удалить нельзя');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить папку?'),
        content: Text('Папка «${folderLabel(f.path)}» и все письма в ней будут удалены.'),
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
        ref.read(selectedMessageProvider.notifier).state = null;
      }
      ref.invalidate(foldersProvider);
      if (context.mounted) _toast(context, 'Папка удалена');
    } catch (e) {
      if (context.mounted) _toast(context, 'Ошибка: $e');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final current = ref.watch(currentAccountProvider);
    final foldersAsync = ref.watch(foldersProvider);
    final selected = ref.watch(selectedFolderPathProvider);
    final unified = ref.watch(unifiedProvider);
    final isWide = MediaQuery.of(context).size.width > 800;

    void closeDrawer() {
      if (!isWide) Navigator.pop(context);
    }

    void openUnified() {
      ref.read(unifiedProvider.notifier).state = true;
      ref.read(selectedFolderPathProvider.notifier).state = null;
      ref.read(selectedMessageProvider.notifier).state = null;
      _exitSelection(ref);
      closeDrawer();
    }

    void openFolder(String p) {
      ref.read(unifiedProvider.notifier).state = false;
      ref.read(selectedFolderPathProvider.notifier).state = p;
      ref.read(selectedMessageProvider.notifier).state = null;
      _exitSelection(ref);
      closeDrawer();
    }

    return SafeArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF2F6BFF), Color(0xFF00C2D1)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Row(children: const [
            Icon(Icons.mail, color: Colors.white),
            SizedBox(width: 10),
            Text('NexusMail',
                style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          ]),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: DropdownButtonFormField<String>(
            value: unified
                ? '__all__'
                : (accounts.any((a) => a.id == current?.id) ? current?.id : null),
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Аккаунт', border: OutlineInputBorder()),
            items: [
              const DropdownMenuItem<String>(
                value: '__all__',
                child: Text('Все аккаунты', overflow: TextOverflow.ellipsis),
              ),
              ...accounts.map((a) => DropdownMenuItem<String>(
                    value: a.id,
                    child: Text(a.email, overflow: TextOverflow.ellipsis),
                  )),
            ],
            onChanged: (id) async {
              if (id == null) return;
              if (id == '__all__') {
                openUnified();
                return;
              }
              final a = accounts.firstWhere((e) => e.id == id);
              await _switch(context, ref, a);
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Wrap(spacing: 4, runSpacing: 4, children: [
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddAccountScreen())),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Добавить'),
            ),
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AccountsScreen())),
              icon: const Icon(Icons.people_outline, size: 18),
              label: const Text('Аккаунты'),
            ),
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactsScreen())),
              icon: const Icon(Icons.contacts_outlined, size: 18),
              label: const Text('Книга'),
            ),
            TextButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OutboxScreen())),
              icon: const Icon(Icons.outbox_outlined, size: 18),
              label: const Text('Исходящие'),
            ),
            IconButton(
              tooltip: 'Удалить текущий аккаунт',
              icon: const Icon(Icons.delete_outline, size: 20),
              onPressed: current == null
                  ? null
                  : () async {
                      ref.read(accountsProvider.notifier).removeAccount(current.id);
                      await ref.read(mailServiceProvider).disconnect();
                      ref.read(currentAccountProvider.notifier).state = null;
                      ref.read(selectedMessageProvider.notifier).state = null;
                      _exitSelection(ref);
                      ref.invalidate(foldersProvider);
                      await ref.read(hubProvider).sync(ref.read(accountsProvider));
                      ref.read(hubRevisionProvider.notifier).state++;
                    },
            ),
          ]),
        ),
        const Divider(height: 1),
        ListTile(
          dense: true,
          leading: const Icon(Icons.all_inbox),
          title: const Text('Все входящие'),
          selected: unified,
          selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
          onTap: openUnified,
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            const Expanded(child: Text('Папки', style: TextStyle(fontWeight: FontWeight.bold))),
            IconButton(
              tooltip: 'Создать папку',
              icon: const Icon(Icons.create_new_folder_outlined),
              onPressed: () => _createFolder(context, ref),
            ),
          ]),
        ),
        Expanded(
          child: foldersAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, st) => Center(child: Text('Ошибка: $e')),
            data: (folders) {
              final labelCounts = <String, int>{};
              for (final f in folders) {
                final l = folderLabel(f.path);
                labelCounts[l] = (labelCounts[l] ?? 0) + 1;
              }
              if (folders.isEmpty) return const Center(child: Text('Папки не загружены'));
              return ListView(
                children: folders.map((f) {
                  final p = f.path;
                  final active = !unified &&
                      ((selected == p) || (selected == null && p.toUpperCase() == 'INBOX'));
                  return ListTile(
                    dense: true,
                    leading: Icon(folderIcon(p)),
                    title: Text(
                        (labelCounts[folderLabel(p)] ?? 0) > 1
                            ? '${folderLabel(p)} · $p'
                            : folderLabel(p),
                        overflow: TextOverflow.ellipsis),
                    selected: active,
                    selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
                    onTap: () => openFolder(p),
                    onLongPress: () => _deleteFolder(context, ref, f),
                  );
                }).toList(),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _MessagesPane extends ConsumerStatefulWidget {
  final double width;
  const _MessagesPane({required this.width});
  @override
  ConsumerState<_MessagesPane> createState() => _MessagesPaneState();
}

class _MessagesPaneState extends ConsumerState<_MessagesPane> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    Future.microtask(_syncTimer);
  }

  void _syncTimer() {
    if (!mounted) return;
    final sec = ref.read(settingsProvider).pollSeconds;
    _timer?.cancel();
    if (sec > 0) {
      _timer = Timer.periodic(Duration(seconds: sec), (_) async {
                  final folder = ref.read(selectedFolderPathProvider);
                  final isInbox = folder == null || folder.toUpperCase() == 'INBOX';
                  final notifier = ref.read(messagesProvider.notifier);
                  final before = ref.read(messagesProvider).items.map(msgKey).toSet();
                  await notifier.checkForNew();
                  if (!mounted || !isInbox) return;
                  final fresh = ref
                      .read(messagesProvider)
                      .items
                      .where((m) => !before.contains(msgKey(m)))
                      .toList();
                  if (fresh.isEmpty) return;
                  final n = await RulesEngine.apply(ref, fresh, folderPath: folder);
                  if (n > 0 && mounted) _toast(context, 'Правила применены: $n');
                });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _toggle(MimeMessage m) {
    final ids = {...ref.read(selectedIdsProvider)};
    final k = msgKey(m);
    if (ids.contains(k)) {
      ids.remove(k);
    } else {
      ids.add(k);
    }
    ref.read(selectedIdsProvider.notifier).state = ids;
    ref.read(selectionModeProvider.notifier).state = ids.isNotEmpty;
  }

  List<MimeMessage> _selected() {
    final ids = ref.read(selectedIdsProvider);
    return ref.read(messagesProvider).items.where((m) => ids.contains(msgKey(m))).toList();
  }

  Future<void> _run(void Function() done, Future<void> Function() task, String okText) async {
    ref.read(bulkBusyProvider.notifier).state = true;
    try {
      await task();
      done();
      if (mounted && okText.isNotEmpty) _toast(context, okText);
    } catch (e) {
      if (mounted) _toast(context, 'Ошибка: $e');
    } finally {
      ref.read(bulkBusyProvider.notifier).state = false;
    }
  }

  Future<void> _markAllRead() async {
    final msgs = ref.read(messagesProvider).items.where((m) => !m.isSeen).toList();
    if (msgs.isEmpty) return;
    final keys = msgs.map(msgKey).toSet();
    await _run(
      () => _exitSelection(ref),
      () => ref.read(hubProvider).setSeenBulk(msgs, true, folderPath: ref.read(selectedFolderPathProvider)).then(
            (_) => ref.read(messagesProvider.notifier).markSeenBulk(keys, true),
          ),
      'Отмечено прочитанными: ${msgs.length}',
    );
  }

Future<void> _deleteOne(MimeMessage msg) async {
    final keys = {msgKey(msg)};
    await _run(
      () {
        ref.read(messagesProvider.notifier).removeItems(keys);
        final open = ref.read(selectedMessageProvider);
        if (open != null && msgKey(open) == msgKey(msg)) {
          ref.read(selectedMessageProvider.notifier).state = null;
        }
      },
      () => ref.read(hubProvider).removeBulk([msg], folderPath: ref.read(selectedFolderPathProvider)),
      'Письмо удалено',
    );
  }

  Future<void> _toggleSeenOne(MimeMessage msg) async {
    final keys = {msgKey(msg)};
    final seen = !msg.isSeen;
    await _run(
      () => ref.read(messagesProvider.notifier).markSeenBulk(keys, seen),
      () => ref.read(hubProvider).setSeenBulk([msg], seen, folderPath: ref.read(selectedFolderPathProvider)),
      '',
    );
  }

  Future<void> _bulkSeen(bool seen) async {
    final msgs = _selected();
    if (msgs.isEmpty) return;
    final ids = ref.read(selectedIdsProvider);
    await _run(
      () {
        ref.read(messagesProvider.notifier).markSeenBulk(ids, seen);
        _exitSelection(ref);
      },
      () => ref.read(hubProvider).setSeenBulk(msgs, seen, folderPath: ref.read(selectedFolderPathProvider)),
      '',
    );
  }

  Future<void> _bulkFlag(bool flagged) async {
    final msgs = _selected();
    if (msgs.isEmpty) return;
    final ids = ref.read(selectedIdsProvider);
    await _run(
      () {
        ref.read(messagesProvider.notifier).markFlaggedBulk(ids, flagged);
        _exitSelection(ref);
      },
      () => ref.read(hubProvider).setFlaggedBulk(msgs, flagged, folderPath: ref.read(selectedFolderPathProvider)),
      flagged ? 'Добавлено в избранное' : 'Убрано из избранного',
    );
  }

Future<void> _bulkDelete() async {
    final msgs = _selected();
    if (msgs.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить письма?'),
        content: Text('Выбранные письма (${msgs.length}) будут перемещены в корзину.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true) return;
    final ids = ref.read(selectedIdsProvider);
    await _run(
      () {
        ref.read(messagesProvider.notifier).removeItems(ids);
        ref.read(selectedMessageProvider.notifier).state = null;
        _exitSelection(ref);
      },
      () => ref.read(hubProvider).removeBulk(msgs, folderPath: ref.read(selectedFolderPathProvider)),
      'Удалено: ${msgs.length}',
    );
  }

  Future<void> _bulkMove() async {
    final msgs = _selected();
    if (msgs.isEmpty) return;
    final folder = ref.read(selectedFolderPathProvider);
    final folders = ref.read(foldersProvider).asData?.value ?? <Mailbox>[];
    final target = await showDialog<Mailbox>(
      context: context,
      builder: (dctx) => SimpleDialog(
        title: const Text('Переместить в папку'),
        children: folders
            .where((f) => f.path != folder)
            .map((f) => SimpleDialogOption(onPressed: () => Navigator.pop(dctx, f), child: Text(folderLabel(f.path))))
            .toList(),
      ),
    );
    if (target == null) return;
    final ids = ref.read(selectedIdsProvider);
    await _run(
      () {
        ref.read(messagesProvider.notifier).removeItems(ids);
        ref.read(selectedMessageProvider.notifier).state = null;
        _exitSelection(ref);
      },
      () => ref.read(hubProvider).moveBulk(msgs, target, folderPath: folder),
      'Перемещено: ${msgs.length}',
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(settingsProvider.select((s) => s.pollSeconds), (_, __) => _syncTimer());

    final state = ref.watch(messagesProvider);
    final visible = ref.watch(visibleMessagesProvider);
    final unread = ref.watch(unreadCountProvider);
    final flaggedCount = ref.watch(flaggedCountProvider);
    final starredOnly = ref.watch(starredOnlyProvider);
    final folder = ref.watch(selectedFolderPathProvider);
    final notifier = ref.read(messagesProvider.notifier);
    final selectionMode = ref.watch(selectionModeProvider);
    final ids = ref.watch(selectedIdsProvider);
    final busy = ref.watch(bulkBusyProvider);
    final compact = ref.watch(settingsProvider.select((s) => s.compact));
    final colorCoding = ref.watch(settingsProvider.select((s) => s.colorCoding));
    final isWide = MediaQuery.of(context).size.width > 800;
    final opened = ref.watch(selectedMessageProvider);
    final cs = Theme.of(context).colorScheme;

    Widget content;
    if (state.loading && state.items.isEmpty && state.cached.isEmpty) {
      content = const Center(child: CircularProgressIndicator());
    } else if (state.items.isNotEmpty) {
      content = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels >= n.metrics.maxScrollExtent - 300) notifier.loadMore();
          return false;
        },
        child: RefreshIndicator(
          onRefresh: notifier.refresh,
          child: ListView.builder(
            itemCount: visible.length + (state.hasMore ? 1 : 0),
            itemBuilder: (context, i) {
              if (i >= visible.length) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: state.loadingMore
                      ? const Center(child: CircularProgressIndicator())
                      : Center(
                          child: TextButton.icon(
                            onPressed: notifier.loadMore,
                            icon: const Icon(Icons.expand_more),
                            label: const Text('Загрузить ещё'),
                          ),
                        ),
                );
              }
              final msg = visible[i];
              final from = senderOf(msg);
              final label = from?.personalName ?? from?.email ?? '?';
              final k = msgKey(msg);
              final checked = ids.contains(k);
              return Dismissible(
                key: ValueKey('swipe_$k'),
                direction: DismissDirection.horizontal,
                confirmDismiss: (dir) async {
                  if (dir == DismissDirection.endToStart) {
                    await _deleteOne(msg);
                  } else {
                    await _toggleSeenOne(msg);
                  }
                  return false;
                },
                background: Container(
                  color: cs.error,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  child: Icon(Icons.delete, color: cs.onError),
                ),
                secondaryBackground: Container(
                  color: cs.tertiary,
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.only(left: 20),
                  child: Icon(Icons.mark_email_unread, color: cs.onTertiary),
                ),
                child: ListTile(
                  dense: compact,
                  visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
                  selected: selectionMode ? checked : (opened != null && msgKey(opened) == k),
                  selectedTileColor: cs.primaryContainer,
                  tileColor: rowTint(msg, cs, colorCoding),
                  leading: selectionMode
                      ? Checkbox(value: checked, onChanged: (_) => _toggle(msg))
                      : CircleAvatar(
                          radius: compact ? 14 : 20,
                          backgroundColor: colorCoding ? senderColor(label) : (msg.isSeen ? cs.surfaceContainerHighest : cs.primary),
                          child: Text(
                            label.isNotEmpty ? label[0].toUpperCase() : '?',
                            style: TextStyle(
                              color: colorCoding ? Colors.white : (msg.isSeen ? cs.onSurface : cs.onPrimary),
                              fontWeight: FontWeight.bold,
                              fontSize: compact ? 12 : 15,
                            ),
                          ),
                        ),
                  title: Text(subjectOf(msg),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: msg.isSeen ? FontWeight.normal : FontWeight.bold,
                        fontSize: compact ? 13 : 15,
                      )),
                  subtitle: Text('$label · ${dateTextOf(msg)}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              if (msg.isAnswered)
                                const Padding(padding: EdgeInsets.only(right: 2), child: Icon(Icons.reply_all, color: Colors.green, size: 15)),
                              if (msg.isFlagged)
                                const Padding(padding: EdgeInsets.only(right: 2), child: Icon(Icons.star, color: Colors.amber, size: 16)),
                              IconButton(
                                tooltip: msg.isSeen ? 'Отметить непрочитанным' : 'Отметить прочитанным',
                                icon: Icon(msg.isSeen ? Icons.mark_email_unread_outlined : Icons.mark_email_read_outlined),
                                iconSize: 18,
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                onPressed: busy ? null : () => _toggleSeenOne(msg),
                              ),
                              IconButton(
                                tooltip: 'Удалить письмо',
                                icon: const Icon(Icons.delete_outline),
                                iconSize: 18,
                                color: cs.error,
                                visualDensity: VisualDensity.compact,
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                onPressed: busy ? null : () => _deleteOne(msg),
                              ),
                            ]),
                  onTap: () {
                    if (selectionMode) {
                      _toggle(msg);
                      return;
                    }
                    if (!msg.isSeen) {
                                ref.read(messagesProvider.notifier).markSeenBulk({msgKey(msg)}, true);
                              }
                              if (isWide) {
                                ref.read(selectedMessageProvider.notifier).state = msg;
                              } else {
                      Navigator.push(context,
                          MaterialPageRoute(builder: (_) => MessageViewScreen(message: msg, folderPath: folder)));
                    }
                  },
                  onLongPress: () => _toggle(msg),
                ),
              );
            },
          ),
        ),
      );
    } else if (state.cached.isNotEmpty) {
      content = ListView.builder(
        itemCount: state.cached.length,
        itemBuilder: (context, i) {
          final c = state.cached[i];
          final label = c.fromName.isNotEmpty ? c.fromName : c.fromEmail;
          return ListTile(
            dense: compact,
            leading: CircleAvatar(radius: compact ? 14 : 20, child: Text(label.isNotEmpty ? label[0].toUpperCase() : '?')),
            title: Text(c.subject, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
            subtitle: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            trailing: Text(c.date, style: const TextStyle(fontSize: 11, color: Colors.grey)),
            onTap: () {
                        final m = MimeMessage();
                        m.uid = c.uid;
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => MessageViewScreen(
                                    message: m, folderPath: folder, titleOverride: c.subject)));
                      },
          );
        },
      );
    } else if (state.error != null) {
      content = Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Ошибка: ${state.error}', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: notifier.refresh, child: const Text('Повторить')),
        ]),
      );
    } else {
      content = Center(child: Text(starredOnly ? 'Нет избранных писем' : 'Ничего не найдено'));
    }

    return SizedBox(
      width: widget.width,
      child: Column(children: [
                  if (state.loading) const LinearProgressIndicator(minHeight: 2),
        if (selectionMode)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              IconButton(tooltip: 'Отменить выбор', icon: const Icon(Icons.close), onPressed: () => _exitSelection(ref)),
              Text('Выбрано: ${ids.length}'),
              if (busy)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                )
              else ...[
                IconButton(tooltip: 'Прочитано', icon: const Icon(Icons.mark_email_read), onPressed: ids.isEmpty ? null : () => _bulkSeen(true)),
                IconButton(tooltip: 'Непрочитано', icon: const Icon(Icons.mark_email_unread), onPressed: ids.isEmpty ? null : () => _bulkSeen(false)),
                IconButton(tooltip: 'В избранное', icon: const Icon(Icons.star_border), onPressed: ids.isEmpty ? null : () => _bulkFlag(true)),
                IconButton(tooltip: 'Убрать звезду', icon: const Icon(Icons.star), onPressed: ids.isEmpty ? null : () => _bulkFlag(false)),
                IconButton(tooltip: 'Переместить', icon: const Icon(Icons.drive_file_move), onPressed: ids.isEmpty ? null : _bulkMove),
                IconButton(tooltip: 'Удалить', icon: const Icon(Icons.delete), onPressed: ids.isEmpty ? null : _bulkDelete),
              ],
            ]),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Поиск по загруженным...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
              ),
              onChanged: (v) => ref.read(searchQueryProvider.notifier).state = v,
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                FilterChip(
                  label: const Text('Непрочитанные'),
                  selected: ref.watch(unreadOnlyProvider),
                  onSelected: (v) => ref.read(unreadOnlyProvider.notifier).state = v,
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('Избранные'),
                  selected: ref.watch(starredOnlyProvider),
                  onSelected: (v) => ref.read(starredOnlyProvider.notifier).state = v,
                ),
                const SizedBox(width: 6),
                FilterChip(
                  label: const Text('Отвеченные'),
                  selected: ref.watch(answeredOnlyProvider),
                  onSelected: (v) => ref.read(answeredOnlyProvider.notifier).state = v,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Flexible(child: Text('Загружено: ${state.items.length}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Colors.grey))),
              const SizedBox(width: 8),
              if (unread > 0)
                Flexible(child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(20)),
                  child: Text('непрочитанных $unread', style: TextStyle(fontSize: 11, color: cs.onPrimary)),
                )),
              const Spacer(),
              
              IconButton(
                tooltip: 'Отметить все прочитанными',
                icon: const Icon(Icons.done_all),
                iconSize: 20,
                onPressed: (unread == 0 || busy) ? null : _markAllRead,
              ),
            ]),
          ),
          const SizedBox(height: 4),
        ],
        if (state.newCount > 0)
          Material(
            color: cs.tertiaryContainer,
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.fiber_new),
              title: Text('Новых писем: ${state.newCount}'),
              trailing: IconButton(icon: const Icon(Icons.close), onPressed: notifier.clearNew),
            ),
          ),
        if (state.cached.isNotEmpty)
          Material(
            color: cs.errorContainer,
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.cloud_off),
              title: Text(state.loading
                          ? 'Обновление с сервера… показана сохранённая копия'
                          : 'Офлайн — сохранённая копия списка'),
              trailing: IconButton(icon: const Icon(Icons.refresh), onPressed: notifier.refresh),
            ),
          ),
        Expanded(child: content),
      ]),
    );
  }
}
