import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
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
    final from = senderOf(m);
    return Scaffold(
      appBar: AppBar(title: Text(subjectOf(m))),
      body: FutureBuilder<MimeMessage>(
        future: _full,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) return Center(child: Text('Ошибка: ${snap.error}'));
          final msg = snap.data!;
          final html = msg.decodeTextHtmlPart();
          final plain = msg.decodeTextPlainPart();
          final attachments = msg.findContentInfo(disposition: ContentDisposition.attachment).length;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(subjectOf(m), style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text('От: ${from?.personalName ?? ''} <${from?.email ?? ''}>'),
              Text('Дата: ${dateTextOf(m)}'),
              if (attachments > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Chip(
                    avatar: const Icon(Icons.attach_file, size: 18),
                    label: Text('Вложений: $attachments'),
                  ),
                ),
              const Divider(height: 24),
              if (html != null && html.trim().isNotEmpty)
                HtmlWidget(html)
              else
                SelectableText(plain ?? '(пустое письмо)'),
            ]),
          );
        },
      ),
    );
  }
}
