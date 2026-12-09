import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/mail_providers.dart';
import '../../providers/settings_providers.dart';
import '../tb_theme.dart';
import 'folder_labels.dart';
import '../screens/search_screen.dart';
import '../screens/shortcuts_screen.dart';

class TopBar extends ConsumerWidget {
  const TopBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unified = ref.watch(unifiedProvider);
    final path = ref.watch(selectedFolderPathProvider);
    final title = unified ? 'Все входящие' : (path == null ? 'Входящие' : folderLabel(path));
    final acc = ref.watch(currentAccountProvider);
    return Container(
      height: 38,
      color: Tb.pane(context),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(children: [
        Icon(unified ? Icons.all_inbox : folderIcon(path ?? 'INBOX'), size: 16, color: Tb.accent(context)),
        const SizedBox(width: 8),
        Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(unified ? 'все ящики' : (acc?.email ?? ''),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: Tb.muted(context))),
        ),
        IconButton(
          tooltip: 'Поиск по всем письмам',
          iconSize: 17,
          icon: const Icon(Icons.search),
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen())),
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
          tooltip: 'Сочетания клавиш (?)',
          iconSize: 17,
          icon: const Icon(Icons.keyboard_outlined),
          onPressed: () => showShortcuts(context),
        ),
        IconButton(
          tooltip: 'Получить почту (F5)',
          iconSize: 17,
          icon: const Icon(Icons.refresh),
          onPressed: () => ref.read(messagesProvider.notifier).refresh(),
        ),
      ]),
    );
  }
}
