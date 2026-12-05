import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/mail_providers.dart';
import 'screens/add_account_screen.dart';

class AdaptiveMailList extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider);
    final currentAccount = ref.watch(currentAccountProvider);
    final isWide = MediaQuery.of(context).size.width > 800;

    if (accounts.isEmpty) {
      return Scaffold(
        appBar: AppBar(
          title: Text('NexusMail'),
          centerTitle: true,
        ),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.mail_outline, size: 80, color: Colors.grey),
              SizedBox(height: 16),
              Text('Нет добавленных аккаунтов', style: TextStyle(fontSize: 18, color: Colors.grey)),
              SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddAccountScreen())),
                icon: Icon(Icons.add),
                label: Text('Добавить аккаунт'),
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            _FoldersPane(width: 260, accounts: accounts, currentAccount: currentAccount),
            _MailListPane(width: 380),
            Expanded(child: _MailViewPane()),
          ],
        ),
      );
    } else {
      return Scaffold(
        appBar: AppBar(
          title: Text('NexusMail'),
          centerTitle: true,
          actions: [
            IconButton(
              icon: Icon(Icons.add),
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddAccountScreen())),
            ),
          ],
        ),
        body: _MailListPane(width: MediaQuery.of(context).size.width),
        bottomNavigationBar: NavigationBar(
          destinations: [
            NavigationDestination(icon: Icon(Icons.inbox_outlined), selectedIcon: Icon(Icons.inbox), label: 'Входящие'),
            NavigationDestination(icon: Icon(Icons.send_outlined), selectedIcon: Icon(Icons.send), label: 'Отправленные'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Настройки'),
          ],
        ),
      );
    }
  }
}

class _FoldersPane extends StatelessWidget {
  final double width;
  final List accounts;
  final currentAccount;
  
  const _FoldersPane({required this.width, required this.accounts, required this.currentAccount});
  
  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(right: BorderSide(color: Theme.of(context).dividerColor, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.all(20),
            child: Text('Папки', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          ),
          _FolderTile(icon: Icons.inbox, label: 'Входящие', count: 12, isSelected: true),
          _FolderTile(icon: Icons.send, label: 'Отправленные', count: 0),
          _FolderTile(icon: Icons.drafts, label: 'Черновики', count: 3),
          _FolderTile(icon: Icons.star, label: 'Избранные', count: 5),
          _FolderTile(icon: Icons.delete, label: 'Корзина', count: 0),
        ],
      ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final bool isSelected;
  
  const _FolderTile({required this.icon, required this.label, this.count = 0, this.isSelected = false});
  
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isSelected ? Theme.of(context).colorScheme.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: Icon(icon, color: isSelected ? Theme.of(context).colorScheme.primary : Colors.grey),
        title: Text(label, style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
        trailing: count > 0 ? Container(
          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text('$count', style: TextStyle(color: Colors.white, fontSize: 12)),
        ) : null,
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
    
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(right: BorderSide(color: Theme.of(context).dividerColor, width: 1)),
      ),
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.all(16),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Поиск писем...',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainerHighest,
              ),
            ),
          ),
          Expanded(
            child: messagesAsync.when(
              loading: () => Center(child: CircularProgressIndicator()),
              error: (err, stack) => Center(child: Text('Ошибка: $err')),
              data: (messages) {
                if (messages.isEmpty) {
                  return Center(child: Text('Нет писем'));
                }
                return ListView.builder(
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    final envelope = msg.decodeEnvelope();
                    return _MailTile(
                      subject: envelope.subject ?? 'Без темы',
                      sender: envelope.from?.first?.name ?? envelope.from?.first?.email ?? 'Неизвестно',
                      time: envelope.date?.toString().substring(0, 16) ?? '',
                      isUnread: !msg.isSeen,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MailTile extends StatelessWidget {
  final String subject;
  final String sender;
  final String time;
  final bool isUnread;
  
  const _MailTile({required this.subject, required this.sender, required this.time, this.isUnread = false});
  
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: isUnread ? Theme.of(context).colorScheme.primaryContainer.withOpacity(0.3) : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.primary,
          child: Text(sender.isNotEmpty ? sender[0] : '?', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
        title: Text(subject, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: isUnread ? FontWeight.bold : FontWeight.normal)),
        subtitle: Text(sender, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Text(time, style: TextStyle(color: Colors.grey, fontSize: 12)),
      ),
    );
  }
}

class _MailViewPane extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.mail_outline, size: 80, color: Colors.grey),
            SizedBox(height: 16),
            Text('Выберите письмо для просмотра', style: TextStyle(color: Colors.grey, fontSize: 16)),
          ],
        ),
      ),
    );
  }
}
