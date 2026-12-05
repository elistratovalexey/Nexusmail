import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/account.dart';
import '../providers/mail_providers.dart';
import 'screens/add_account_screen.dart';
import 'screens/compose_screen.dart';
import 'screens/message_view_screen.dart';

String folderLabel(String path) {
  final p = path.toLowerCase();
  if (p == 'inbox') return 'Входящие';
  if (p.contains('sent')) return 'Отправленные';
  if (p.contains('draft')) return 'Черновики';
  if (p.contains('trash') || p.contains('deleted')) return 'Корзина';
  if (p.contains('junk') || p.contains('spam')) return 'Спам';
  return path;
}

IconData folderIcon(String path) {
  final p = path.toLowerCase();
  if (p == 'inbox') return Icons.inbox;
  if (p.contains('sent')) return Icons.send;
  if (p.contains('draft')) return Icons.drafts;
  if (p.contains('trash') || p.contains('deleted')) return Icons.delete;
  if (p.contains('junk') || p.contains('spam')) return Icons.report;
  return Icons.folder;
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
            const Icon(Icons.mail_outline, size: 80, color: Colors.grey),
            const SizedBox(height: 16),
            const Text('Нет добавленных аккаунтов', style: TextStyle(fontSize: 18, color: Colors.grey)),
            const SizedBox(height: 24),
            ElevatedButton.icon(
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
              tooltip: 'Обновить',
              icon: const Icon(Icons.refresh),
              onPressed: () => ref.read(messagesProvider.notifier).refresh(),
            ),
          ],
        ),
        body: Row(children: const [
          SizedBox(width: 280, child: _Sidebar()),
          _MessagesPane(width: 400),
          Expanded(child: Center(child: Text('Выберите письмо для просмотра', style: TextStyle(color: Colors.grey)))),
        ]),
        floatingActionButton: compose,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          Center(child: Padding(padding: const EdgeInsets.only(right: 12), child: Text('v$version', style: const TextStyle(fontSize: 12, color: Colors.grey)))),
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
      ref.read(selectedFolderPathProvider.notifier).state = null;
      ref.invalidate(foldersProvider);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final current = ref.watch(currentAccountProvider);
    final foldersAsync = ref.watch(foldersProvider);
    final selected = ref.watch(selectedFolderPathProvider);
    final version = ref.watch(appVersionProvider).asData?.value ?? '';
    final isWide = MediaQuery.of(context).size.width > 800;

    void openFolder(String p) {
      ref.read(selectedFolderPathProvider.notifier).state = p;
      if (!isWide) Navigator.pop(context);
    }

    return SafeArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text('NexusMail v$version', style: Theme.of(context).textTheme.titleLarge),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: DropdownButtonFormField<String>(
            value: accounts.any((a) => a.id == current?.id) ? current?.id : null,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Аккаунт', border: OutlineInputBorder()),
            items: accounts
                .map((a) => DropdownMenuItem<String>(value: a.id, child: Text(a.email, overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (id) async {
              if (id == null) return;
              final a = accounts.firstWhere((e) => e.id == id);
              await _switch(context, ref, a);
            },
          ),
        ),
        Row(children: [
          TextButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddAccountScreen())),
            icon: const Icon(Icons.add),
            label: const Text('Добавить'),
          ),
          IconButton(
            tooltip: 'Удалить текущий аккаунт',
            icon: const Icon(Icons.delete_outline),
            onPressed: current == null
                ? null
                : () async {
                    ref.read(accountsProvider.notifier).removeAccount(current.id);
                    await ref.read(mailServiceProvider).disconnect();
                    ref.read(currentAccountProvider.notifier).state = null;
                    ref.invalidate(foldersProvider);
                  },
          ),
        ]),
        const Divider(),
        Expanded(
          child: foldersAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, s) => Center(child: Text('Ошибка: $e')),
            data: (folders) {
              if (folders.isEmpty) return const Center(child: Text('Папки не загружены'));
              return ListView(
                children: folders.map((f) {
                  final p = f.path;
                  final active = (selected == p) || (selected == null && p.toUpperCase() == 'INBOX');
                  return ListTile(
                    leading: Icon(folderIcon(p)),
                    title: Text(folderLabel(p), overflow: TextOverflow.ellipsis),
                    selected: active,
                    selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
                    onTap: () => openFolder(p),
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

class _MessagesPane extends ConsumerWidget {
  final double width;
  const _MessagesPane({required this.width});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(messagesProvider);
    final visible = ref.watch(visibleMessagesProvider);
    final folder = ref.watch(selectedFolderPathProvider);
    final notifier = ref.read(messagesProvider.notifier);

    Widget content;
    if (state.loading && state.items.isEmpty) {
      content = const Center(child: CircularProgressIndicator());
    } else if (state.error != null && state.items.isEmpty) {
      content = Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Ошибка: ${state.error}', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          ElevatedButton(onPressed: notifier.refresh, child: const Text('Повторить')),
        ]),
      );
    } else if (visible.isEmpty) {
      content = const Center(child: Text('Ничего не найдено'));
    } else {
      content = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels >= n.metrics.maxScrollExtent - 300) {
            notifier.loadMore();
          }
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
              return ListTile(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => MessageViewScreen(message: msg, folderPath: folder)),
                ),
                leading: CircleAvatar(child: Text(label.isNotEmpty ? label[0] : '?')),
                title: Text(subjectOf(msg),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: msg.isSeen ? FontWeight.normal : FontWeight.bold)),
                subtitle: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Text(dateTextOf(msg), style: const TextStyle(fontSize: 11, color: Colors.grey)),
              );
            },
          ),
        ),
      );
    }

    return SizedBox(
      width: width,
      child: Column(children: [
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
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('Загружено писем: ${state.items.length}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ),
        ),
        Expanded(child: content),
      ]),
    );
  }
}
