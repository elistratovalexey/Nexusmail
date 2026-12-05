import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/mail_providers.dart';
import 'screens/add_account_screen.dart';
import 'screens/message_view_screen.dart';
import 'screens/compose_screen.dart';

class AdaptiveMailList extends ConsumerWidget {
  const AdaptiveMailList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final isWide = MediaQuery.of(context).size.width > 800;

    if (accounts.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('NexusMail'), centerTitle: true),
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

    final listPane = _MailListPane(width: isWide ? 380 : double.infinity);

    if (isWide) {
      return Scaffold(
        body: Row(children: [const _FoldersPane(width: 260), listPane, const Expanded(child: _MailViewPane())]),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ComposeScreen())),
          icon: const Icon(Icons.edit),
          label: const Text('Написать'),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('NexusMail'),
        centerTitle: true,
        actions: [IconButton(icon: const Icon(Icons.add), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddAccountScreen())))],
      ),
      body: listPane,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ComposeScreen())),
        icon: const Icon(Icons.edit),
        label: const Text('Написать'),
      ),
      bottomNavigationBar: NavigationBar(destinations: const [
        NavigationDestination(icon: Icon(Icons.inbox_outlined), selectedIcon: Icon(Icons.inbox), label: 'Входящие'),
        NavigationDestination(icon: Icon(Icons.send_outlined), selectedIcon: Icon(Icons.send), label: 'Отправленные'),
        NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Настройки'),
      ]),
    );
  }
}

class _FoldersPane extends StatelessWidget {
  final double width;
  const _FoldersPane({required this.width});
  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, border: Border(right: BorderSide(color: Theme.of(context).dividerColor))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
        Padding(padding: EdgeInsets.all(20), child: Text('Папки', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold))),
        _FolderTile(icon: Icons.inbox, label: 'Входящие', isSelected: true),
        _FolderTile(icon: Icons.send, label: 'Отправленные'),
        _FolderTile(icon: Icons.drafts, label: 'Черновики'),
        _FolderTile(icon: Icons.delete, label: 'Корзина'),
      ]),
    );
  }
}

class _FolderTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  const _FolderTile({required this.icon, required this.label, this.isSelected = false});
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: isSelected ? Theme.of(context).colorScheme.primaryContainer : Colors.transparent, borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: Icon(icon, color: isSelected ? Theme.of(context).colorScheme.primary : Colors.grey),
        title: Text(label, style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
      ),
    );
  }
}

class _MailListPane extends ConsumerWidget {
  final double width;
  const _MailListPane({required this.width});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messagesAsync = ref.watch(messagesProvider);
    return SizedBox(
      width: width,
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(decoration: InputDecoration(hintText: 'Поиск писем...', prefixIcon: const Icon(Icons.search), border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true)),
        ),
        Expanded(
          child: messagesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, s) => Center(child: Text('Ошибка: $e')),
            data: (messages) {
              if (messages.isEmpty) return const Center(child: Text('Нет писем'));
              return RefreshIndicator(
                onRefresh: () async => ref.invalidate(messagesProvider),
                child: ListView.builder(
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final msg = messages[i];
                    final from = msg.from?.first;
                    final date = msg.decodeDate();
                    final label = from?.personalName ?? from?.email ?? '?';
                    return ListTile(
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => MessageViewScreen(message: msg))),
                      leading: CircleAvatar(child: Text(label.isNotEmpty ? label[0] : '?')),
                      title: Text(msg.decodeSubject() ?? 'Без темы', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: msg.isSeen ? FontWeight.normal : FontWeight.bold)),
                      subtitle: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: Text(date != null ? date.toString().substring(0, 16) : '', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                    );
                  },
                ),
              );
            },
          ),
        ),
      ]),
    );
  }
}

class _MailViewPane extends StatelessWidget {
  const _MailViewPane();
  @override
  Widget build(BuildContext context) {
    return const Center(child: Text('Выберите письмо для просмотра', style: TextStyle(color: Colors.grey)));
  }
}
