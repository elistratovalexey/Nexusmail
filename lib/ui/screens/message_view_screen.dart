import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../../providers/mail_providers.dart';

class MessageViewScreen extends ConsumerStatefulWidget {
  final MimeMessage message;
  final String? folderPath;
  const MessageViewScreen({super.key, required this.message, this.folderPath});
  @override
  ConsumerState<MessageViewScreen> createState() => _MessageViewScreenState();
}

class _MessageViewScreenState extends ConsumerState<MessageViewScreen> {
  late Future<MimeMessage> _full;

  @override
  void initState() {
    super.initState();
    _full = ref.read(mailServiceProvider).fetchFullMessage(widget.message, folderPath: widget.folderPath);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final from = m.from?.first;
    return Scaffold(
      appBar: AppBar(title: Text(m.decodeSubject() ?? 'Без темы')),
      body: FutureBuilder<MimeMessage>(
        future: _full,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return Center(child: Text('Ошибка: ${snap.error}'));
          final msg = snap.data!;
          final body = msg.decodeTextPlainPart() ?? msg.decodeTextHtmlPart() ?? '(пустое письмо)';
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(m.decodeSubject() ?? 'Без темы', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text('От: ${from?.personalName ?? ''} <${from?.email ?? ''}>'),
              Text('Дата: ${m.decodeDate() ?? ''}'),
              const Divider(height: 24),
              SelectableText(body),
            ]),
          );
        },
      ),
    );
  }
}
