import 'package:flutter/material.dart';

class AdaptiveMailList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width > 800;
    
    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            _FoldersPane(width: 260),
            _MailListPane(width: 380),
            Expanded(child: _MailViewPane()),
          ],
        ),
      );
    } else {
      return Scaffold(
        appBar: AppBar(
          title: Text('NexusMail', style: TextStyle(fontWeight: FontWeight.bold)),
          centerTitle: true,
          elevation: 0,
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
  const _FoldersPane({required this.width});
  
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

class _MailListPane extends StatelessWidget {
  final double width;
  const _MailListPane({required this.width});
  
  @override
  Widget build(BuildContext context) {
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
            child: ListView(
              children: [
                _MailTile(subject: 'Добро пожаловать в NexusMail!', sender: 'Команда NexusMail', time: '10:30', isUnread: true),
                _MailTile(subject: 'Ваш аккаунт создан', sender: 'GitHub', time: '09:15', isUnread: true),
                _MailTile(subject: 'Обновление безопасности', sender: 'Google', time: 'Вчера'),
              ],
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
          child: Text(sender[0], style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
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
