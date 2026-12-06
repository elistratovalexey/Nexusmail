import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/mail_providers.dart';
import 'message_view_screen.dart';

class ThreadScreen extends ConsumerWidget {
  final MailThread thread;
  final String? folderPath;
  const ThreadScreen({super.key, required this.thread, this.folderPath});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(thread.title)),
      body: Column(children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          color: cs.surfaceContainerHighest,
          child: Text('Писем в переписке: ${thread.messages.length} · непрочитанных: ${thread.unread}',
              style: const TextStyle(fontSize: 13)),
        ),
        Expanded(
          child: ListView.separated(
            itemCount: thread.messages.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              final m = thread.messages[i];
              final from = senderOf(m);
              final label = from?.personalName ?? from?.email ?? '?';
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: m.isSeen ? cs.surfaceContainerHighest : cs.primary,
                  child: Text(label.isNotEmpty ? label[0].toUpperCase() : '?',
                      style: TextStyle(color: m.isSeen ? cs.onSurface : cs.onPrimary, fontWeight: FontWeight.bold)),
                ),
                title: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: m.isSeen ? FontWeight.normal : FontWeight.bold)),
                subtitle: Text(subjectOf(m), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (m.isFlagged) const Padding(padding: EdgeInsets.only(right: 4), child: Icon(Icons.star, color: Colors.amber, size: 16)),
                  Text(dateTextOf(m), style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ]),
                onTap: () {
                  if (!m.isSeen) {
                    ref.read(messagesProvider.notifier).markSeenBulk({msgKey(m)}, true);
                  }
                  Navigator.push(context,
                      MaterialPageRoute(builder: (_) => MessageViewScreen(message: m, folderPath: folderPath)));
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}
