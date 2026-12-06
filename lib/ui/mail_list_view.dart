import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../models/account.dart';
import '../providers/mail_providers.dart';
import 'screens/add_account_screen.dart';
import 'screens/compose_screen.dart';
import 'screens/message_view_screen.dart';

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
              tooltip: 'Обновить',
              icon: const Icon(Icons.refresh),
              onPressed: () => ref.read(messagesProvider.notifier).refresh(),
            ),
          ],
        ),
        body: Row(children: [
          const SizedBox(width: 280, child: _Sidebar()),
          const _MessagesPane(width: 400),
          Expanded(
            child: opened == null
                ? const Center(child: Text('Выберите письмо для просмотра', style: TextStyle(color: Colors.grey)))
                : MessageViewScreen(
                    key: ValueKey(msgKey(opened)),
                    message: opened,
                    folderPath: path,
                    embedded: true,
                  ),
          ),
        ]),
        floatingActionButton: compose,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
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
      ref.read(selectedFolderPathProvider.notifier).state = null;
      ref.read(selectedMessageProvider.notifier).state = null;
      _exitSelection(ref);
      ref.invalidate(foldersProvider);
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
    final isWide = MediaQuery.of(context).size.width > 800;

    void openFolder(String p) {
      ref.read(selectedFolderPathProvider.notifier).state = p;
      ref.read(selectedMessageProvider.notifier).state = null;
      _exitSelection(ref);
      if (!isWide) Navigator.pop(context);
    }

    return SafeArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text('NexusMail', style: Theme.of(context).textTheme.titleLarge),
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
                    ref.read(selectedMessageProvider.notifier).state = null;
                    _exitSelection(ref);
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

  void _toggle(WidgetRef ref, MimeMessage m) {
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

  List<MimeMessage> _selected(WidgetRef ref) {
    final ids = ref.read(selectedIdsProvider);
    return ref.read(messagesProvider).items.where((m) => ids.contains(msgKey(m))).toList();
  }

  Future<void> _bulkSeen(BuildContext context, WidgetRef ref, bool seen) async {
    final msgs = _selected(ref);
    if (msgs.isEmpty) return;
    final ids = ref.read(selectedIdsProvider);
    ref.read(bulkBusyProvider.notifier).state = true;
    try {
      await ref.read(mailServiceProvider).setSeenBulk(msgs, seen, folderPath: ref.read(selectedFolderPathProvider));
      ref.read(messagesProvider.notifier).markSeenBulk(ids, seen);
      _exitSelection(ref);
    } catch (e) {
      if (context.mounted) _toast(context, 'Ошибка: $e');
    } finally {
      ref.read(bulkBusyProvider.notifier).state = false;
    }
  }

  Future<void> _bulkDelete(BuildContext context, WidgetRef ref) async {
    final msgs = _selected(ref);
    if (msgs.isEmpty) return;
    final ids = ref.read(selectedIdsProvider);
    ref.read(bulkBusyProvider.notifier).state = true;
    try {
      await ref.read(mailServiceProvider).removeBulk(msgs, folderPath: ref.read(selectedFolderPathProvider));
      ref.read(messagesProvider.notifier).removeItems(ids);
      ref.read(selectedMessageProvider.notifier).state = null;
      _exitSelection(ref);
      if (context.mounted) _toast(context, 'Удалено: ${msgs.length}');
    } catch (e) {
      if (context.mounted) _toast(context, 'Ошибка: $e');
    } finally {
      ref.read(bulkBusyProvider.notifier).state = false;
    }
  }

  Future<void> _bulkMove(BuildContext context, WidgetRef ref) async {
    final msgs = _selected(ref);
    if (msgs.isEmpty) return;
    final folder = ref.read(selectedFolderPathProvider);
    final folders = ref.read(foldersProvider).asData?.value ?? <Mailbox>[];
    final target = await showDialog<Mailbox>(
      context: context,
      builder: (dctx) => SimpleDialog(
        title: const Text('Переместить в папку'),
        children: folders
            .where((f) => f.path != folder)
            .map((f) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(dctx, f),
                  child: Text(folderLabel(f.path)),
                ))
            .toList(),
      ),
    );
    if (target == null) return;
    final ids = ref.read(selectedIdsProvider);
    ref.read(bulkBusyProvider.notifier).state = true;
    try {
      await ref.read(mailServiceProvider).moveBulk(msgs, target, folderPath: folder);
      ref.read(messagesProvider.notifier).removeItems(ids);
      ref.read(selectedMessageProvider.notifier).state = null;
      _exitSelection(ref);
      if (context.mounted) _toast(context, 'Перемещено: ${msgs.length}');
    } catch (e) {
      if (context.mounted) _toast(context, 'Ошибка: $e');
    } finally {
      ref.read(bulkBusyProvider.notifier).state = false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(messagesProvider);
    final visible = ref.watch(visibleMessagesProvider);
    final folder = ref.watch(selectedFolderPathProvider);
    final notifier = ref.read(messagesProvider.notifier);
    final selectionMode = ref.watch(selectionModeProvider);
    final ids = ref.watch(selectedIdsProvider);
    final busy = ref.watch(bulkBusyProvider);
    final isWide = MediaQuery.of(context).size.width > 800;
    final opened = ref.watch(selectedMessageProvider);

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
              final k = msgKey(msg);
              final isChecked = ids.contains(k);
              return ListTile(
                selected: selectionMode ? isChecked : (opened != null && msgKey(opened) == k),
                selectedTileColor: Theme.of(context).colorScheme.primaryContainer,
                leading: selectionMode
                    ? Checkbox(value: isChecked, onChanged: (_) => _toggle(ref, msg))
                    : CircleAvatar(child: Text(label.isNotEmpty ? label[0] : '?')),
                title: Text(subjectOf(msg),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: msg.isSeen ? FontWeight.normal : FontWeight.bold)),
                subtitle: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Text(dateTextOf(msg), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                onTap: () {
                  if (selectionMode) {
                    _toggle(ref, msg);
                    return;
                  }
                  if (isWide) {
                    ref.read(selectedMessageProvider.notifier).state = msg;
                  } else {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => MessageViewScreen(message: msg, folderPath: folder)),
                    );
                  }
                },
                onLongPress: () => _toggle(ref, msg),
              );
            },
          ),
        ),
      );
    }

    return SizedBox(
      width: width,
      child: Column(children: [
        if (selectionMode)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              IconButton(tooltip: 'Отменить выбор', icon: const Icon(Icons.close), onPressed: () => _exitSelection(ref)),
              Text('Выбрано: ${ids.length}'),
              if (busy)
                const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
              else ...[
                IconButton(tooltip: 'Прочитано', icon: const Icon(Icons.mark_email_read), onPressed: ids.isEmpty ? null : () => _bulkSeen(context, ref, true)),
                IconButton(tooltip: 'Непрочитано', icon: const Icon(Icons.mark_email_unread), onPressed: ids.isEmpty ? null : () => _bulkSeen(context, ref, false)),
                IconButton(tooltip: 'Переместить', icon: const Icon(Icons.drive_file_move), onPressed: ids.isEmpty ? null : () => _bulkMove(context, ref)),
                IconButton(tooltip: 'Удалить', icon: const Icon(Icons.delete), onPressed: ids.isEmpty ? null : () => _bulkDelete(context, ref)),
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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Загружено: ${state.items.length} · долгое нажатие = выбор',
                  style: const TextStyle(fontSize: 12, color: Colors.grey)),
            ),
          ),
        ],
        Expanded(child: content),
      ]),
    );
  }
}
