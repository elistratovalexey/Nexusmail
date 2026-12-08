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
        ],
      ),
      drawer: Drawer(backgroundColor: Tb.pane(context), child: const FolderPane()),
      body: const MessageList(),
      bottomNavigationBar: const StatusBar(),
    );
  }
}
