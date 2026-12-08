import 'package:flutter/material.dart';

String folderLabel(String path) {
  var p = path;
  if (p.toUpperCase().startsWith('INBOX/')) p = p.substring(6);
  final l = p.toLowerCase();
  if (l == 'inbox') return 'Входящие';
  if (l.contains('sent') || l.contains('отправ')) return 'Отправленные';
  if (l.contains('draft') || l.contains('чернов')) return 'Черновики';
  if (l.contains('trash') || l.contains('deleted') || l.contains('корзин') || l.contains('удален')) return 'Корзина';
  if (l.contains('junk') || l.contains('spam') || l.contains('спам')) return 'Спам';
  if (l.contains('arch')) return 'Архив';
  if (l == 'notes') return 'Заметки';
  if (l == 'social') return 'Соцсети';
  if (l == 'newsletters') return 'Рассылки';
  if (l == 'news') return 'Новости';
  if (l == 'receipts') return 'Чеки';
  return p;
}

IconData folderIcon(String path) {
  final l = path.toLowerCase();
  if (l == 'inbox') return Icons.inbox_outlined;
  if (l.contains('sent')) return Icons.send_outlined;
  if (l.contains('draft')) return Icons.drafts_outlined;
  if (l.contains('trash') || l.contains('deleted') || l.contains('удален')) return Icons.delete_outline;
  if (l.contains('junk') || l.contains('spam')) return Icons.report_outlined;
  if (l.contains('arch')) return Icons.archive_outlined;
  if (l.contains('social')) return Icons.people_outline;
  if (l.contains('news')) return Icons.newspaper_outlined;
  if (l.contains('receipt')) return Icons.receipt_long_outlined;
  return Icons.folder_outlined;
}

bool isSystemFolder(String path) {
  final l = path.toLowerCase();
  return l == 'inbox' || l.contains('sent') || l.contains('draft') || l.contains('trash') ||
      l.contains('deleted') || l.contains('junk') || l.contains('spam') || l.contains('arch');
}
