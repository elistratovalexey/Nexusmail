import 'package:flutter/material.dart';

class AdaptiveMailList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 800) {
          // Windows 11: 3 колонки
          return Row(
            children: [
              _FoldersPane(width: 250),
              _MailListPane(width: 350),
              Expanded(child: _MailViewPane()),
            ],
          );
        } else {
          // Android: Одна колонка с навигацией
          return Scaffold(
            appBar: AppBar(title: Text('NexusMail')),
            body: _MailListPane(width: constraints.maxWidth),
            bottomNavigationBar: NavigationBar(
              destinations: [
                NavigationDestination(icon: Icon(Icons.inbox), label: 'Входящие'),
                NavigationDestination(icon: Icon(Icons.settings), label: 'Настройки'),
              ],
            ),
          );
        }
      },
    );
  }
}

// --- Временные заглушки виджетов для успешной компиляции ---
class _FoldersPane extends StatelessWidget {
  final double width;
  const _FoldersPane({required this.width});
  @override
  Widget build(BuildContext context) => Container(width: width, color: Colors.grey[200], child: Center(child: Text('Папки')));
}

class _MailListPane extends StatelessWidget {
  final double width;
  const _MailListPane({required this.width});
  @override
  Widget build(BuildContext context) => Container(width: width, color: Colors.white, child: Center(child: Text('Список писем')));
}

class _MailViewPane extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(color: Colors.grey[100], child: Center(child: Text('Просмотр письма')));
}
