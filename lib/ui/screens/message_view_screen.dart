import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../providers/mail_providers.dart';
import 'compose_screen.dart';

class MessageViewScreen extends ConsumerStatefulWidget {
  final MimeMessage message;
  final String? folderPath;
  final bool embedded;
  const MessageViewScreen({super.key, required this.message, this.folderPath, this.embedded = false});
  @override
  ConsumerState<MessageViewScreen> createState() => _MessageViewScreenState();
}

class _MessageViewScreenState extends ConsumerState<MessageViewScreen> {
  late Future<MimeMessage> _full;
  MimeMessage? _loaded;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _full = ref.read(mailServiceProvider).fetchFullMessage(widget.message, folderPath: widget.folderPath);
    _full.then((m) {
      if (mounted) setState(() => _loaded = m);
    }).catchError((_) {});
  }

  bool get _isDraft => (widget.folderPath ?? '').toLowerCase().contains('draft');

  Future<void> _editDraft() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ComposeScreen(draft: _loaded, folderPath: widget.folderPath)),
    );
    if (!mounted) return;
    ref.read(messagesProvider.notifier).refresh();
    if (widget.embedded) ref.read(selectedMessageProvider.notifier).state = null;
  }

  String _size(int? b) {
    if (b == null) return '';
    if (b < 1024) return '$b Б';
    if (b < 1048576) return '${(b / 1024).toStringAsFixed(1)} КБ';
    return '${(b / 1048576).toStringAsFixed(1)} МБ';
  }

  IconData _icon(ContentInfo i) {
    if (i.isImage) return Icons.image;
    if (i.isVideo) return Icons.movie;
    if (i.isAudio) return Icons.audiotrack;
    if (i.isText) return Icons.description;
    return Icons.insert_drive_file;
  }

  Future<void> _openAttachment(MimeMessage msg, ContentInfo info) async {
    setState(() => _busy = true);
    try {
      final part = msg.getPart(info.fetchId);
      final bytes = part?.decodeContentBinary();
      if (bytes == null) throw Exception('Вложение недоступно');
      final dir = await getTemporaryDirectory();
      final raw = info.fileName ?? 'attachment_${info.fetchId}';
      final name = raw.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(bytes);
      await Share.shareXFiles([XFile(file.path)], text: name);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final from = senderOf(m);

    final replyBtn = IconButton(
      tooltip: 'Ответить',
      icon: const Icon(Icons.reply),
      onPressed: _loaded == null
          ? null
          : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(original: _loaded))),
    );
    final fwdBtn = IconButton(
      tooltip: 'Переслать',
      icon: const Icon(Icons.forward),
      onPressed: _loaded == null
          ? null
          : () => Navigator.push(
              context, MaterialPageRoute(builder: (_) => ComposeScreen(original: _loaded, isForward: true))),
    );
    final editBtn = IconButton(
      tooltip: 'Редактировать черновик',
      icon: const Icon(Icons.edit_note),
      onPressed: (_loaded == null || !_isDraft) ? null : _editDraft,
    );

    final content = FutureBuilder<MimeMessage>(
      future: _full,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) return Center(child: Text('Ошибка: ${snap.error}'));
        final msg = snap.data!;
        final html = msg.decodeTextHtmlPart();
        final plain = msg.decodeTextPlainPart();
        final files = msg.findContentInfo(disposition: ContentDisposition.attachment);
        return Stack(children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(subjectOf(m), style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text('От: ${from?.personalName ?? ''} <${from?.email ?? ''}>'),
              Text('Дата: ${dateTextOf(m)}'),
              const Divider(height: 24),
              if (html != null && html.trim().isNotEmpty)
                HtmlWidget(html)
              else
                SelectableText(plain ?? '(пустое письмо)'),
              if (files.isNotEmpty) ...[
                const Divider(height: 32),
                Text('Вложения (${files.length})', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                ...files.map((f) => Card(
                      child: ListTile(
                        leading: Icon(_icon(f)),
                        title: Text(f.fileName ?? 'вложение', overflow: TextOverflow.ellipsis),
                        subtitle: Text(_size(f.size)),
                        trailing: const Icon(Icons.download),
                        onTap: _busy ? null : () => _openAttachment(msg, f),
                      ),
                    )),
              ],
            ]),
          ),
          if (_busy)
            const Positioned.fill(
              child: ColoredBox(color: Colors.black38, child: Center(child: CircularProgressIndicator())),
            ),
        ]);
      },
    );

    if (widget.embedded) {
      return Column(children: [
        Row(children: [
          replyBtn,
          fwdBtn,
          if (_isDraft) editBtn,
          const Spacer(),
          IconButton(
            tooltip: 'Закрыть',
            icon: const Icon(Icons.close),
            onPressed: () => ref.read(selectedMessageProvider.notifier).state = null,
          ),
        ]),
        const Divider(height: 1),
        Expanded(child: content),
      ]);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(subjectOf(m)),
        actions: [replyBtn, fwdBtn, if (_isDraft) editBtn],
      ),
      body: content,
    );
  }
}
