import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../models/account.dart';
import '../providers/mail_providers.dart';
import '../providers/settings_providers.dart';
import '../providers/tabs_providers.dart';
import '../providers/ui_providers.dart';
import '../services/mail_hub.dart';
import '../services/mail_dates.dart';
import '../services/rules_engine.dart';
import '../services/desktop_notifier.dart';
import '../providers/outbox_providers.dart';
import 'tb_theme.dart';
import 'screens/add_account_screen.dart';
import 'screens/accounts_screen.dart';
import 'screens/contacts_screen.dart';
import 'screens/outbox_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/search_screen.dart';
import 'screens/rules_screen.dart';
import 'screens/backup_screen.dart';
import 'screens/compose_screen.dart';
import 'screens/thread_screen.dart';
import 'screens/message_view_screen.dart';

String folderLabel(String path) {
  var p = path;
  if (p.toUpperCase().startsWith('INBOX/')) p = p.substring(6);
  final l = p.toLowerCase();
  if (l == 'inbox') return 'Входящие';
  if (l.contains('sent') || l.contains('отправ')) return 'Отправленные';
  if (l.contains('draft') || l.contains('чернов')) return 'Черновики';
  if (l.contains('trash') || l.contains('deleted') || l.contains('корзин') || l.contains('удален')) return 'Корзина';
  if (l.contains('junk') || l.contains('spam') || l.contains('спам')) return 'Спам';
  if (l.contains('arch')) return 'Архив';
  if (l == 'notes') return 'Заметки';
  if (l == 'social') return 'Соцсети';
  if (l == 'newsletters') return 'Рассылки';
  if (l == 'news') return 'Новости';
  if (l == 'receipts') return 'Чеки';
  return p;
}

IconData folderIcon(String path) {
  final l = path.toLowerCase();
  if (l == 'inbox') return Icons.inbox_outlined;
  if (l.contains('sent')) return Icons.send_outlined;
  if (l.contains('draft')) return Icons.drafts_outlined;
  if (l.contains('trash') || l.contains('deleted') || l.contains('удален')) return Icons.delete_outline;
  if (l.contains('junk') || l.contains('spam')) return Icons.report_outlined;
  if (l.contains('arch')) return Icons.archive_outlined;
  if (l.contains('social')) return Icons.people_outline;
  if (l.contains('news')) return Icons.newspaper_outlined;
  if (l.contains('receipt')) return Icons.receipt_long_outlined;
  return Icons.folder_outlined;
}

bool isSystemFolder(String path) {
  final l = path.toLowerCase();
  return l == 'inbox' || l.contains('sent') || l.contains('draft') || l.contains('trash') ||
      l.contains('deleted') || l.contains('junk') || l.contains('spam') || l.contains('arch');
}

void _toast(BuildContext c, String t) =>
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(t)));

void _exitSelection(WidgetRef ref) {
  ref.read(selectionModeProvider.notifier).state = false;
  ref.read(selectedIdsProvider.notifier).state = <String>{};
}

const _palette = <Color>[
  Color(0xFF0060DF), Color(0xFF058B00), Color(0xFFD70022), Color(0xFFFFA436),
  Color(0xFF9059FF), Color(0xFF0090ED), Color(0xFFB833E1), Color(0xFF008787),
];

Color senderColor(String seed) {
  var h = 0;
  for (final c in seed.codeUnits) { h = (h * 31 + c) & 0x7fffffff; }
  return _palette[h % _palette.length];
}

class _Row {
  final String? header;
  final MimeMessage? mail;
  const _Row.header(String this.header) : mail = null;
  const _Row.mail(MimeMessage this.mail) : header = null;
}

String _groupLabel(DateTime? d) {
  if (d == null) return 'Без даты';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Сегодня';
  if (diff == 1) return 'Вчера';
  if (diff > 1 && diff < 7) return 'На этой неделе';
  return MailDates.short(d);
}

List<_Row> buildRows(List<MimeMessage> list, bool grouped) {
  if (!grouped) return list.map((m) => _Row.mail(m)).toList();
  final out = <_Row>[];
  String? last;
  for (final m in list) {
    final h = _groupLabel(dateOf(m));
    if (h != last) { out.add(_Row.header(h)); last = h; }
    out.add(_Row.mail(m));
  }
  return out;
}


MimeMessage? currentMessage(WidgetRef ref) {
  final id = ref.read(activeTabProvider);
  for (final t in ref.read(tabsProvider)) {
    if (t.id == id && t.message != null) return t.message;
  }
  return ref.read(selectedMessageProvider);
}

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
    for (final k in keys) { ref.read(tabsProvider.notifier).close('msg-$k'); }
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
  final folder = ref.read(selectedFolderPathProvider);
  ref.read(selectedMessageProvider.notifier).state = m;
  ref.read(tabsProvider.notifier).openMessage(m, folder);
  ref.read(activeTabProvider.notifier).state = 'msg-${msgKey(m)}';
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
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyW): () {
      final id = ref.read(activeTabProvider);
      if (id != mailTabId) {
        ref.read(tabsProvider.notifier).close(id);
        ref.read(activeTabProvider.notifier).state = mailTabId;
      }
    },
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.tab): () {
      final tabs = ref.read(tabsProvider);
      final i = tabs.indexWhere((t) => t.id == ref.read(activeTabProvider));
      if (tabs.isNotEmpty) ref.read(activeTabProvider.notifier).state = tabs[(i + 1) % tabs.length].id;
    },
    LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.shift, LogicalKeyboardKey.keyK): () =>
        ref.read(filterFocusProvider).requestFocus(),
    const SingleActivator(LogicalKeyboardKey.f5): () => ref.read(messagesProvider.notifier).refresh(),
  };
}

class AdaptiveMailList extends ConsumerWidget {
  const AdaptiveMailList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final wide = MediaQuery.of(context).size.width >= 1000;
    final layout = ref.watch(settingsProvider.select((e) => e.layoutMode));
    final unified = ref.watch(unifiedProvider);
    final path = ref.watch(selectedFolderPathProvider);
    final title = unified ? 'Все входящие' : (path == null ? 'Входящие' : folderLabel(path));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(tabsProvider.notifier).renameMailTab(title);
    });

    if (accounts.isEmpty) return const _WelcomeScreen();

    final tabs = ref.watch(tabsProvider);
    final active = ref.watch(activeTabProvider);
    final activeTab = tabs.firstWhere((t) => t.id == active, orElse: () => tabs.first);
    final preview = ref.watch(selectedMessageProvider);

    Widget reader;
    if (activeTab.message != null) {
      reader = MessageViewScreen(
        key: ValueKey(activeTab.id),
        message: activeTab.message!,
        folderPath: activeTab.folderPath,
        embedded: true,
      );
    } else if (preview != null) {
      reader = MessageViewScreen(
        key: ValueKey(msgKey(preview)),
        message: preview,
        folderPath: path,
        embedded: true,
      );
    } else {
      reader = const _EmptyReader();
    }

    if (wide) {
      final shell = Scaffold(
        backgroundColor: Tb.bg(context),
        body: Row(children: [
          const _SpacesRail(),
          VerticalDivider(width: 1, color: Tb.border(context)),
          Expanded(
            child: Column(children: [
              const _TabStrip(),
              Divider(height: 1, color: Tb.border(context)),
              Expanded(
                child: LayoutBuilder(builder: (ctx, c) {
                  final folderW = c.maxWidth < 1300 ? 220.0 : 260.0;
                  final listW = (c.maxWidth * 0.36).clamp(330.0, 560.0).toDouble();
                  final pane = SizedBox(width: folderW, child: const ClipRect(child: _FolderPane()));
                  final sep = VerticalDivider(width: 1, color: Tb.border(context));
                  if (layout == 'classic') {
                    return Row(children: [
                      pane,
                      sep,
                      Expanded(
                        child: Column(children: [
                          Expanded(flex: 5, child: ClipRect(child: const _MessageList())),
                          Divider(height: 1, color: Tb.border(context)),
                          Expanded(flex: 6, child: ClipRect(child: reader)),
                        ]),
                      ),
                    ]);
                  }
                  if (layout == 'list') {
                    return Row(children: [
                      pane,
                      sep,
                      Expanded(child: ClipRect(child: const _MessageList())),
                    ]);
                  }
                  return Row(children: [
                    pane,
                    sep,
                    SizedBox(width: listW, child: ClipRect(child: const _MessageList())),
                    VerticalDivider(width: 1, color: Tb.border(context)),
                    Expanded(child: ClipRect(child: reader)),
                  ]);
                }),
              ),
              Divider(height: 1, color: Tb.border(context)),
              const _StatusBar(),
            ]),
          ),
        ]),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ComposeScreen())),
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Написать'),
        ),
      );
      return CallbackShortcuts(
        bindings: globalKeys(context, ref),
        child: Focus(autofocus: true, child: shell),
      );
    }

    return Scaffold(
      backgroundColor: Tb.bg(context),
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Поиск',
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen())),
          ),
          IconButton(
            tooltip: 'Написать',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ComposeScreen())),
          ),
        ],
      ),
      drawer: Drawer(backgroundColor: Tb.pane(context), child: const _FolderPane()),
      body: const _MessageList(),
      bottomNavigationBar: const _StatusBar(),
    );
  }
}

class _WelcomeScreen extends ConsumerWidget {
  const _WelcomeScreen();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(appVersionProvider).asData?.value ?? '';
    return Scaffold(
      backgroundColor: Tb.bg(context),
      body: Center(
        child: Container(
          width: 460,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Tb.surface(context),
            border: Border.all(color: Tb.border(context)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: Tb.accent(context), borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.mail_outline, color: Colors.white, size: 34),
            ),
            const SizedBox(height: 18),
            Text('NexusMail $v', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text('Подключите почтовый ящик, чтобы начать работу',
                textAlign: TextAlign.center, style: TextStyle(color: Tb.muted(context))),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddAccountScreen())),
              icon: const Icon(Icons.add),
              label: const Text('Добавить аккаунт'),
            ),
          ]),
        ),
      ),
    );
  }
}

class _EmptyReader extends StatelessWidget {
  const _EmptyReader();

  @override
  Widget build(BuildContext context) => Container(
        color: Tb.surface(context),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.mark_email_unread_outlined, size: 46, color: Tb.muted(context)),
            const SizedBox(height: 12),
            Text('Выберите сообщение', style: TextStyle(color: Tb.muted(context))),
          ]),
        ),
      );
}

class _SpacesRail extends ConsumerWidget {
  const _SpacesRail();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outbox = ref.watch(outboxProvider).length;
    Widget item(IconData icon, String tip, VoidCallback onTap, {bool active = false, int badge = 0}) {
      return Tooltip(
        message: tip,
        waitDuration: const Duration(milliseconds: 400),
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: 52,
            height: 46,
            margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 3),
            decoration: BoxDecoration(
              color: active ? Tb.accent(context).withValues(alpha: .16) : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
              border: Border(left: BorderSide(color: active ? Tb.accent(context) : Colors.transparent, width: 3)),
            ),
            child: Stack(alignment: Alignment.center, children: [
              Icon(icon, size: 21, color: active ? Tb.accent(context) : Tb.muted(context)),
              if (badge > 0)
                Positioned(
                  right: 8, top: 7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(color: Tb.danger, borderRadius: BorderRadius.circular(8)),
                    child: Text('$badge', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                  ),
                ),
            ]),
          ),
        ),
      );
    }

    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

    return Container(
      width: 58,
      color: Tb.rail(context),
      child: Column(children: [
        const SizedBox(height: 8),
        Container(
          width: 34, height: 34,
          decoration: BoxDecoration(color: Tb.accent(context), borderRadius: BorderRadius.circular(6)),
          child: const Icon(Icons.mail, color: Colors.white, size: 19),
        ),
        const SizedBox(height: 10),
        item(Icons.inbox_outlined, 'Почта', () {
          ref.read(activeTabProvider.notifier).state = mailTabId;
        }, active: ref.watch(activeTabProvider) == mailTabId),
        item(Icons.contacts_outlined, 'Адресная книга', () => go(const ContactsScreen())),
        item(Icons.outbox_outlined, 'Исходящие', () => go(const OutboxScreen()), badge: outbox),
        item(Icons.search, 'Поиск по письмам', () => go(const SearchScreen())),
        item(Icons.rule_folder_outlined, 'Правила', () => go(const RulesScreen())),
        item(Icons.people_outline, 'Аккаунты', () => go(const AccountsScreen())),
        item(Icons.backup_outlined, 'Резервная копия', () => go(const BackupScreen())),
        const Spacer(),
        item(Icons.settings_outlined, 'Настройки', () => go(const SettingsScreen())),
        const SizedBox(height: 8),
      ]),
    );
  }
}

class _TabStrip extends ConsumerWidget {
  const _TabStrip();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tabs = ref.watch(tabsProvider);
    final active = ref.watch(activeTabProvider);
    return Container(
      height: 36,
      color: Tb.pane(context),
      child: Row(children: [
        Expanded(
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: tabs.map((t) {
              final on = t.id == active;
              return Padding(
                padding: const EdgeInsets.only(left: 4, top: 4, bottom: 0),
                child: InkWell(
                  onTap: () {
                    ref.read(activeTabProvider.notifier).state = t.id;
                    if (t.message == null) ref.read(selectedMessageProvider.notifier).state = null;
                  },
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 240),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: on ? Tb.surface(context) : Colors.transparent,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(5)),
                      border: Border(
                        top: BorderSide(color: on ? Tb.accent(context) : Colors.transparent, width: 2),
                        left: BorderSide(color: on ? Tb.border(context) : Colors.transparent),
                        right: BorderSide(color: on ? Tb.border(context) : Colors.transparent),
                      ),
                    ),
                    child: Row(children: [
                      Icon(t.message == null ? Icons.inbox_outlined : Icons.mail_outline,
                          size: 14, color: on ? Tb.accent(context) : Tb.muted(context)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(t.title,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12.5, fontWeight: on ? FontWeight.w600 : FontWeight.normal)),
                      ),
                      if (t.id != mailTabId) ...[
                        const SizedBox(width: 4),
                        InkWell(
                          onTap: () {
                            ref.read(tabsProvider.notifier).close(t.id);
                            if (on) ref.read(activeTabProvider.notifier).state = mailTabId;
                          },
                          child: Icon(Icons.close, size: 13, color: Tb.muted(context)),
                        ),
                      ],
                    ]),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        PopupMenuButton<String>(
          tooltip: 'Раскладка',
          icon: const Icon(Icons.view_quilt_outlined, size: 17),
          color: Tb.surface(context),
          onSelected: (v) {
            final n = ref.read(settingsProvider.notifier);
            n.update(ref.read(settingsProvider).copyWith(layoutMode: v));
          },
          itemBuilder: (ctx) => const [
            PopupMenuItem(value: 'wide', child: Text('Широкая: список и письмо рядом')),
            PopupMenuItem(value: 'classic', child: Text('Классическая: письмо под списком')),
            PopupMenuItem(value: 'list', child: Text('Только список')),
          ],
        ),
        IconButton(
          tooltip: 'Обновить',
          iconSize: 17,
          icon: const Icon(Icons.refresh),
          onPressed: () => ref.read(messagesProvider.notifier).refresh(),
        ),
        const SizedBox(width: 4),
      ]),
    );
  }
}

class _FolderPane extends ConsumerWidget {
  const _FolderPane();

  Future<void> _switch(BuildContext context, WidgetRef ref, NexusMailAccount a) async {
    final svc = ref.read(mailServiceProvider);
    try {
      await svc.disconnect();
      await svc.connect(a);
      ref.read(currentAccountProvider.notifier).state = a;
      ref.read(unifiedProvider.notifier).state = false;
      ref.read(selectedFolderPathProvider.notifier).state = null;
      ref.read(selectedMessageProvider.notifier).state = null;
      ref.read(activeTabProvider.notifier).state = mailTabId;
      _exitSelection(ref);
      ref.invalidate(foldersProvider);
      await ref.read(hubProvider).sync(ref.read(accountsProvider), primary: svc, currentId: a.id);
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
      if (context.mounted) _toast(context, 'Папка «$name» создана');
    } catch (e) {
      if (context.mounted) _toast(context, 'Ошибка: $e');
    }
  }

  Future<void> _deleteFolder(BuildContext context, WidgetRef ref, Mailbox f) async {
    if (isSystemFolder(f.path)) { _toast(context, 'Системную папку удалить нельзя'); return; }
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
      if (context.mounted) _toast(context, 'Папка удалена');
    } catch (e) {
      if (context.mounted) _toast(context, 'Ошибка: $e');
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
      ref.read(activeTabProvider.notifier).state = mailTabId;
      _exitSelection(ref);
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
                        ref.read(activeTabProvider.notifier).state = mailTabId;
                        _exitSelection(ref);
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
          section('Унифицированные папки'),
          tile(Icons.all_inbox, 'Все входящие', unified, () {
            ref.read(unifiedProvider.notifier).state = true;
            ref.read(selectedFolderPathProvider.notifier).state = null;
            ref.read(selectedMessageProvider.notifier).state = null;
            ref.read(activeTabProvider.notifier).state = mailTabId;
            _exitSelection(ref);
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
                final counts = <String, int>{};
                for (final f in list) {
                  counts[folderLabel(f.path)] = (counts[folderLabel(f.path)] ?? 0) + 1;
                }
                return Scrollbar(
                  child: ListView(
                    padding: const EdgeInsets.only(bottom: 12),
                    children: list.map((f) {
                      final on = !unified && ((selected == f.path) || (selected == null && f.path.toUpperCase() == 'INBOX'));
                      final label = (counts[folderLabel(f.path)] ?? 0) > 1
                          ? '${folderLabel(f.path)} · ${f.path}'
                          : folderLabel(f.path);
                      return tile(folderIcon(f.path), label, on, () => openFolder(f.path),
                          badge: on ? unread : 0, long: () => _deleteFolder(context, ref, f));
                    }).toList(),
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

class _MessageList extends ConsumerStatefulWidget {
  const _MessageList();
  @override
  ConsumerState<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends ConsumerState<_MessageList> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    Future.microtask(_syncTimer);
    Future.microtask(() async {
      if (!mounted) return;
      await ref.read(hubProvider).sync(ref.read(accountsProvider),
          primary: ref.read(mailServiceProvider), currentId: ref.read(currentAccountProvider)?.id);
      if (mounted) ref.read(hubRevisionProvider.notifier).state++;
      final n = await ref.read(outboxProvider.notifier).flush(ref);
      if (n > 0 && mounted) _toast(context, 'Отправлено из исходящих: $n');
    });
  }

  void _syncTimer() {
    if (!mounted) return;
    final sec = ref.read(settingsProvider).pollSeconds;
    _timer?.cancel();
    if (sec <= 0) return;
    _timer = Timer.periodic(Duration(seconds: sec), (_) async {
      final sent = await ref.read(outboxProvider.notifier).flush(ref);
      if (sent > 0 && mounted) _toast(context, 'Отправлено из исходящих: $sent');
      final folder = ref.read(selectedFolderPathProvider);
      final isInbox = folder == null || folder.toUpperCase() == 'INBOX';
      final notifier = ref.read(messagesProvider.notifier);
      final before = ref.read(messagesProvider).items.map(msgKey).toSet();
      final beforeNew = ref.read(messagesProvider).newCount;
      await notifier.checkForNew();
      final afterNew = ref.read(messagesProvider).newCount;
      if (afterNew > beforeNew && ref.read(settingsProvider).notifyNewMail) {
        final preview = ref.read(messagesProvider).items.take(3).map(subjectOf).join('\n');
        await DesktopNotifier.newMail(afterNew - beforeNew, preview);
      }
      if (!mounted || !isInbox) return;
      final fresh = ref.read(messagesProvider).items.where((m) => !before.contains(msgKey(m))).toList();
      if (fresh.isEmpty) return;
      final n = await RulesEngine.apply(ref, fresh, folderPath: folder);
      if (n > 0 && mounted) _toast(context, 'Правила применены: $n');
    });
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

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
      if (mounted && ok.isNotEmpty) _toast(context, ok);
    } catch (e) {
      if (mounted) _toast(context, 'Ошибка: $e');
    } finally {
      ref.read(bulkBusyProvider.notifier).state = false;
    }
  }

  Future<void> _seen(List<MimeMessage> msgs, bool seen) async {
    if (msgs.isEmpty) return;
    final keys = msgs.map(msgKey).toSet();
    await _run(() {
      ref.read(messagesProvider.notifier).markSeenBulk(keys, seen);
      _exitSelection(ref);
    }, () => ref.read(hubProvider).setSeenBulk(msgs, seen, folderPath: ref.read(selectedFolderPathProvider)), '');
  }

  Future<void> _flag(List<MimeMessage> msgs, bool flag) async {
    if (msgs.isEmpty) return;
    final keys = msgs.map(msgKey).toSet();
    await _run(() {
      ref.read(messagesProvider.notifier).markFlaggedBulk(keys, flag);
      _exitSelection(ref);
    }, () => ref.read(hubProvider).setFlaggedBulk(msgs, flag, folderPath: ref.read(selectedFolderPathProvider)), '');
  }

  Future<void> _delete(List<MimeMessage> msgs, {bool confirm = false}) async {
    if (msgs.isEmpty) return;
    if (confirm) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Удалить сообщения?'),
          content: Text('Выбрано: ${msgs.length}. Они будут перемещены в корзину.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
          ],
        ),
      );
      if (ok != true) return;
    }
    final keys = msgs.map(msgKey).toSet();
    await _run(() {
      ref.read(messagesProvider.notifier).removeItems(keys);
      final open = ref.read(selectedMessageProvider);
      if (open != null && keys.contains(msgKey(open))) ref.read(selectedMessageProvider.notifier).state = null;
      for (final k in keys) { ref.read(tabsProvider.notifier).close('msg-$k'); }
      _exitSelection(ref);
    }, () => ref.read(hubProvider).removeBulk(msgs, folderPath: ref.read(selectedFolderPathProvider)),
        msgs.length == 1 ? 'Сообщение удалено' : 'Удалено: ${msgs.length}');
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
      _exitSelection(ref);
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
        const PopupMenuItem(value: 'tab', child: Text('Открыть во вкладке')),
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
      case 'tab': _openMessage(m, ref.read(selectedFolderPathProvider)); break;
      case 'del': await _delete([m]); break;
    }
  }

  Map<ShortcutActivator, VoidCallback> _listKeys() {
    MimeMessage? cur() => currentMessage(ref);
    return <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.delete): () { final m = cur(); if (m != null) _delete([m]); },
      const SingleActivator(LogicalKeyboardKey.keyM): () { final m = cur(); if (m != null) _seen([m], !m.isSeen); },
      const SingleActivator(LogicalKeyboardKey.keyS): () { final m = cur(); if (m != null) _flag([m], !m.isFlagged); },
      const SingleActivator(LogicalKeyboardKey.keyA): () { final m = cur(); if (m != null) _archive([m]); },
      const SingleActivator(LogicalKeyboardKey.keyJ): () { final m = cur(); if (m != null) _junk([m]); },
      const SingleActivator(LogicalKeyboardKey.keyF): () => stepMessage(ref, 1),
      const SingleActivator(LogicalKeyboardKey.keyB): () => stepMessage(ref, -1),
      const SingleActivator(LogicalKeyboardKey.escape): () => _exitSelection(ref),
    };
  }

  void _openMessage(MimeMessage m, String? folder) {
    if (!m.isSeen) ref.read(messagesProvider.notifier).markSeenBulk({msgKey(m)}, true);
    final wide = MediaQuery.of(context).size.width >= 1000;
    if (wide) {
      ref.read(listFocusProvider).requestFocus();
      ref.read(selectedMessageProvider.notifier).state = m;
      ref.read(tabsProvider.notifier).openMessage(m, folder);
      ref.read(activeTabProvider.notifier).state = 'msg-${msgKey(m)}';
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
              if (wide) return card(m);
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
              IconButton(iconSize: 16, icon: const Icon(Icons.close), onPressed: () => _exitSelection(ref)),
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

class _StatusBar extends ConsumerWidget {
  const _StatusBar();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(messagesProvider);
    final unread = ref.watch(unreadCountProvider);
    final acc = ref.watch(currentAccountProvider);
    final hub = ref.watch(hubProvider);
    final v = ref.watch(appVersionProvider).asData?.value ?? '';
    final online = hub.anyConnected;
    return Container(
      height: 24,
      color: Tb.pane(context),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(children: [
        Icon(online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, size: 13,
            color: online ? Tb.success : Tb.danger),
        const SizedBox(width: 6),
        Expanded(
          child: Text(online ? (acc?.email ?? 'Подключено') : 'Нет соединения',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: Tb.muted(context))),
        ),
        Text('Загружено: ${st.items.length}', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
        const SizedBox(width: 12),
        Text('Непрочитанных: $unread', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
        const SizedBox(width: 12),
        Text('v$v', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
      ]),
    );
  }
}
