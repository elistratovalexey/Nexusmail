import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../providers/mail_providers.dart';
import '../../providers/settings_providers.dart';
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
    _full.then((m) async {
                if (!mounted) return;
                setState(() => _loaded = m);
                final key = msgKey(widget.message);
                ref.read(messagesProvider.notifier).markSeenBulk({key}, true);
                try {
                  await ref
                      .read(mailServiceProvider)
                      .setSeenBulk([widget.message], true, folderPath: widget.folderPath);
                } catch (_) {}
              }).catchError((_) {});
  }

  bool get _isDraft => (widget.folderPath ?? '').toLowerCase().contains('draft');

  bool get _flagged => (_loaded ?? widget.message).isFlagged;

  void _closeIfNeeded() {
    if (widget.embedded) {
      ref.read(selectedMessageProvider.notifier).state = null;
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  Future<void> _editDraft() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ComposeScreen(draft: _loaded, folderPath: widget.folderPath)),
    );
    if (!mounted) return;
    ref.read(messagesProvider.notifier).refresh();
    if (widget.embedded) ref.read(selectedMessageProvider.notifier).state = null;
  }

  Future<void> _toggleStar() async {
    final target = !_flagged;
    final keys = {msgKey(widget.message)};
    try {
      await ref.read(mailServiceProvider).setFlaggedBulk([widget.message], target, folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).markFlaggedBulk(keys, target);
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  Future<void> _markUnread() async {
    final keys = {msgKey(widget.message)};
    try {
      await ref.read(mailServiceProvider).setSeenBulk([widget.message], false, folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).markSeenBulk(keys, false);
      _closeIfNeeded();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  Future<void> _move() async {
    final folders = ref.read(foldersProvider).asData?.value ?? <Mailbox>[];
    final target = await showDialog<Mailbox>(
      context: context,
      builder: (dctx) => SimpleDialog(
        title: const Text('Переместить в папку'),
        children: folders
            .where((f) => f.path != widget.folderPath)
            .map((f) => SimpleDialogOption(onPressed: () => Navigator.pop(dctx, f), child: Text(f.path)))
            .toList(),
      ),
    );
    if (target == null) return;
    try {
      await ref.read(mailServiceProvider).moveBulk([widget.message], target, folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).removeItems({msgKey(widget.message)});
      _closeIfNeeded();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  Future<void> _delete() async {
    try {
      await ref.read(mailServiceProvider).removeBulk([widget.message], folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).removeItems({msgKey(widget.message)});
      _closeIfNeeded();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    }
  }

  Future<void> _share() async {
    final msg = _loaded;
    if (msg == null) return;
    final text = msg.decodeTextPlainPart() ?? msg.decodeTextHtmlPart() ?? '';
    await Share.share('${subjectOf(widget.message)}\n\n$text');
  }

  Future<void> _exportEml() async {
    final msg = _loaded;
    if (msg == null) return;
    setState(() => _busy = true);
    try {
      final raw = subjectOf(widget.message).replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
      final name = raw.isEmpty ? 'message' : raw;
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$name.eml');
      await file.writeAsString(msg.renderMessage());
      await Share.shareXFiles([XFile(file.path)], text: '$name.eml');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _themed(Widget child) {
    final mode = ref.watch(settingsProvider.select((s) => s.readerThemeMode));
    if (mode == ThemeMode.system) return child;
    const seed = Color(0xFF2F6BFF);
    final data = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: seed,
        brightness: mode == ThemeMode.dark ? Brightness.dark : Brightness.light,
      ),
      useMaterial3: true,
    );
    return Theme(
      data: data,
      child: ColoredBox(
        color: data.colorScheme.surface,
        child: DefaultTextStyle(
          style: (data.textTheme.bodyMedium ?? const TextStyle()).copyWith(color: data.colorScheme.onSurface),
          child: child,
        ),
      ),
    );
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

  List<Widget> _actions() {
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
    final starBtn = IconButton(
      tooltip: _flagged ? 'Убрать звезду' : 'В избранное',
      icon: Icon(_flagged ? Icons.star : Icons.star_border, color: _flagged ? Colors.amber : null),
      onPressed: _busy ? null : _toggleStar,
    );
    final moreBtn = PopupMenuButton<String>(
      tooltip: 'Ещё',
      onSelected: (v) {
                  if (v == 'share') _share();
                  if (v == 'eml') _exportEml();
        if (v == 'unread') _markUnread();
        if (v == 'move') _move();
        if (v == 'delete') _delete();
        if (v == 'edit') _editDraft();
      },
      itemBuilder: (ctx) => [
        if (_isDraft) const PopupMenuItem(value: 'edit', child: Text('Редактировать черновик')),
                  const PopupMenuItem(value: 'share', child: Text('Поделиться текстом')),
                  const PopupMenuItem(value: 'eml', child: Text('Сохранить как .eml')),
        const PopupMenuItem(value: 'unread', child: Text('Отметить непрочитанным')),
        const PopupMenuItem(value: 'move', child: Text('Переместить…')),
        const PopupMenuItem(value: 'delete', child: Text('Удалить')),
      ],
    );
    return [replyBtn, fwdBtn, starBtn, moreBtn];
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.message;
    final from = senderOf(m);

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
              Row(children: [
                Expanded(child: SelectableText(subjectOf(m), style: Theme.of(context).textTheme.headlineSmall)),
                if (msg.isFlagged) const Icon(Icons.star, color: Colors.amber),
              ]),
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
          ..._actions(),
          const Spacer(),
          IconButton(
            tooltip: 'Закрыть',
            icon: const Icon(Icons.close),
            onPressed: () => ref.read(selectedMessageProvider.notifier).state = null,
          ),
        ]),
        const Divider(height: 1),
        Expanded(child: _themed(content)),
      ]);
    }

    return Scaffold(
      appBar: AppBar(title: Text(subjectOf(m)), actions: _actions()),
      body: _themed(content),
    );
  }
}
