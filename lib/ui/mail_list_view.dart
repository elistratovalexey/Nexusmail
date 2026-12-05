import 'package:flutter/material.dart';

class AdaptiveMailList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 800) {
          // Windows 11: 3 колонки (Папки | Список писем | Окно просмотра)
          return Row(
            children: [
              FoldersPane(width: 250),
              MailListPane(width: 350),
              Expanded(child: MailViewPane()),
            ],
          );
        } else {
          // Android: Навигация через NavigationBar или Drawer
          return NavigationShell(
            child: MailListPane(),
          );
        }
      },
    );
  }
}
