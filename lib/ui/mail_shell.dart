import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/mail_providers.dart';
import '../providers/settings_providers.dart';
import 'tb_theme.dart';
import 'components/folder_labels.dart';
import 'mail/mail_hotkeys.dart';
import 'mail/message_list.dart';
import 'components/spaces_rail.dart';
import 'components/folder_pane.dart';
import 'screens/backup_screen.dart';
import 'screens/accounts_screen.dart';
import 'screens/rules_screen.dart';
import 'screens/snoozed_screen.dart';
import 'screens/outbox_screen.dart';
import 'screens/contacts_screen.dart';
import 'screens/calendar_screen.dart';
import '../providers/launch_providers.dart';
import 'screens/settings_screen.dart';
import 'screens/shortcuts_screen.dart';
import 'components/mobile_spaces_bar.dart';
import 'components/top_bar.dart';
import 'components/status_bar.dart';
import 'components/welcome_screen.dart';
import 'components/empty_reader.dart';
import 'screens/compose_screen.dart';
import 'screens/message_view_screen.dart';
import 'screens/search_screen.dart';

class AdaptiveMailList extends ConsumerWidget {
  const AdaptiveMailList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final intent = ref.read(launchIntentProvider);
      if (intent == null) return;
      ref.read(launchIntentProvider.notifier).state = null;
      if (intent.screen == 'calendar') {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const CalendarScreen()));
      } else if (intent.screen == 'search') {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen()));
      } else if (intent.screen == 'compose') {
        Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(
          initialTo: intent.to,
          initialBody: intent.body,
        )));
      }
    });

    final accounts = ref.watch(accountsProvider);
    final wide = MediaQuery.of(context).size.width >= 1000;
    final layout = ref.watch(settingsProvider.select((e) => e.layoutMode));
    final preview = ref.watch(selectedMessageProvider);
    final path = ref.watch(selectedFolderPathProvider);

    if (accounts.isEmpty) return const WelcomeScreen();

    final reader = preview == null
        ? const EmptyReader()
        : MessageViewScreen(
            key: ValueKey(msgKey(preview)),
            message: preview,
            folderPath: path,
            embedded: true,
          );

    if (wide) {
      final shell = Scaffold(
        backgroundColor: Tb.bg(context),
        body: Row(children: [
          const SpacesRail(),
          VerticalDivider(width: 1, color: Tb.border(context)),
          Expanded(
            child: Column(children: [
              const TopBar(),
              Divider(height: 1, color: Tb.border(context)),
              Expanded(
                child: LayoutBuilder(builder: (ctx, c) {
                  final folderW = c.maxWidth < 1300 ? 220.0 : 260.0;
                  final listW = (c.maxWidth * 0.36).clamp(330.0, 560.0).toDouble();
                  final pane = SizedBox(width: folderW, child: const ClipRect(child: FolderPane()));
                  final sep = VerticalDivider(width: 1, color: Tb.border(context));
                  if (layout == 'classic') {
                    return Row(children: [
                      pane, sep,
                      Expanded(child: Column(children: [
                        Expanded(flex: 5, child: ClipRect(child: const MessageList())),
                        Divider(height: 1, color: Tb.border(context)),
                        Expanded(flex: 6, child: ClipRect(child: reader)),
                      ])),
                    ]);
                  }
                  if (layout == 'list') {
                    return Row(children: [pane, sep, Expanded(child: ClipRect(child: const MessageList()))]);
                  }
                  return Row(children: [
                    pane, sep,
                    SizedBox(width: listW, child: ClipRect(child: const MessageList())),
                    VerticalDivider(width: 1, color: Tb.border(context)),
                    Expanded(child: ClipRect(child: reader)),
                  ]);
                }),
              ),
              Divider(height: 1, color: Tb.border(context)),
              const StatusBar(),
            ]),
          ),
        ]),
      );
      return CallbackShortcuts(
        bindings: globalKeys(context, ref),
        child: Focus(autofocus: true, child: shell),
      );
    }

    final unified = ref.watch(unifiedProvider);
    final title = unified ? 'Все входящие' : (path == null ? 'Входящие' : folderLabel(path));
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
          IconButton(
            tooltip: 'Настройки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
          PopupMenuButton<String>(
            tooltip: 'Разделы',
            icon: const Icon(Icons.more_vert),
            color: Tb.surface(context),
            onSelected: (v) {
              Widget w;
              switch (v) {
                case 'calendar': w = const CalendarScreen(); break;
                case 'contacts': w = const ContactsScreen(); break;
                case 'outbox': w = const OutboxScreen(); break;
                case 'snoozed': w = const SnoozedScreen(); break;
                case 'rules': w = const RulesScreen(); break;
                case 'accounts': w = const AccountsScreen(); break;
                case 'backup': w = const BackupScreen(); break;
                case 'keys': showShortcuts(context); return;
                default: w = const SettingsScreen();
              }
              Navigator.push(context, MaterialPageRoute(builder: (_) => w));
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'calendar', child: Text('Календарь')),
              PopupMenuItem(value: 'contacts', child: Text('Адресная книга')),
              PopupMenuItem(value: 'outbox', child: Text('Исходящие')),
              PopupMenuItem(value: 'snoozed', child: Text('Отложенные')),
              PopupMenuItem(value: 'rules', child: Text('Правила')),
              PopupMenuItem(value: 'accounts', child: Text('Аккаунты')),
              PopupMenuItem(value: 'backup', child: Text('Резервная копия')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'keys', child: Text('Сочетания клавиш')),
              PopupMenuItem(value: 'settings', child: Text('Настройки')),
            ],
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: Tb.pane(context),
        child: Column(children: [
          const Expanded(child: FolderPane()),
          const MobileSpacesBar(),
        ]),
      ),
      body: const MessageList(),
      bottomNavigationBar: const StatusBar(),
    );
  }
}
