import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:share_plus/share_plus.dart';
import '../../providers/mail_providers.dart';
import '../../providers/settings_providers.dart';
import '../../services/message_store.dart';
import '../../services/html_sanitizer.dart';
import '../../services/mime_builder.dart';
import '../../services/file_opener.dart';
import 'compose_screen.dart';

class MessageViewScreen extends ConsumerStatefulWidget {
  final MimeMessage message;
  final String? folderPath;
  final bool embedded;
  final String? titleOverride;
  const MessageViewScreen({super.key, required this.message, this.folderPath, this.embedded = false, this.titleOverride});
  @override
  ConsumerState<MessageViewScreen> createState() => _MessageViewScreenState();
}

class _MessageViewScreenState extends ConsumerState<MessageViewScreen> {
  late Future<StoredMessage> _future;
  StoredMessage? _stored;
  bool _busy = false;
  bool _offline = false;
  bool _showImages = false;

  @override
  void initState() {
    super.initState();
    _open(false);
  }

  void _open(bool force) {
    _future = ref.read(mailServiceProvider).openMessage(widget.message,
        folderPath: widget.folderPath, forceRefresh: force);
    _future.then((s) async {
      if (!mounted) return;
      setState(() {
        _stored = s;
        _offline = !ref.read(mailServiceProvider).isConnected;
      });
      final key = msgKey(widget.message);
      ref.read(messagesProvider.notifier).markSeenBulk({key}, true);
      try {
        await ref.read(mailServiceProvider).setSeenBulk([widget.message], true, folderPath: widget.folderPath);
      } catch (_) {}
    }).catchError((_) {});
  }

  bool _blocked(String html) {
    final on = ref.watch(settingsProvider.select((s) => s.blockRemoteImages));
    return on && !_showImages && HtmlSanitizer.hasRemoteImages(html);
  }

  bool get _isDraft => (widget.folderPath ?? '').toLowerCase().contains('draft');
  bool get _flagged => widget.message.isFlagged;

  String get _quoted {
    final s = _stored;
    if (s == null) return '';
    final body = s.plain.isNotEmpty ? s.plain : (s.html ?? '');
    final lines = body.split('\n').map((l) => '> $l').join('\n');
    return '${s.date} ${s.fromName} <${s.fromEmail}>:\n$lines';
  }

  void _closeIfNeeded() {
    if (widget.embedded) {
      ref.read(selectedMessageProvider.notifier).state = null;
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Widget _themed(Widget child) {
    final mode = ref.watch(settingsProvider.select((s) => s.readerThemeMode));
    if (mode == ThemeMode.system) return child;
    final data = ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF2F6BFF),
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

Future<void> _openAttachment(StoredAttachment a) async {
    setState(() => _busy = true);
    try {
      final path = await ref
          .read(mailServiceProvider)
          .ensureAttachmentFile(widget.message, a, folderPath: widget.folderPath);
      final err = await FileOpener.open(path);
      if (err != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Не удалось открыть: $err'),
          action: SnackBarAction(
            label: 'Поделиться',
            onPressed: () => Share.shareXFiles([XFile(path)], text: a.fileName),
          ),
        ));
      }
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareAttachment(StoredAttachment a) async {
    setState(() => _busy = true);
    try {
      final path = await ref
          .read(mailServiceProvider)
          .ensureAttachmentFile(widget.message, a, folderPath: widget.folderPath);
      await Share.shareXFiles([XFile(path)], text: a.fileName);
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revealInFolder(StoredAttachment a) async {
    setState(() => _busy = true);
    try {
      final path = await ref
          .read(mailServiceProvider)
          .ensureAttachmentFile(widget.message, a, folderPath: widget.folderPath);
      final err = await FileOpener.reveal(path);
      if (err != null) _toast('Не удалось показать: $err');
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareText() async {
    final s = _stored;
    if (s == null) return;
    await Share.share('${s.subject}\n\n${s.plain.isNotEmpty ? s.plain : (s.html ?? '')}');
  }

  Future<void> _exportEml() async {
    final s = _stored;
    if (s == null) return;
    setState(() => _busy = true);
    try {
      final dir = await MessageStore.dirFor(
          ref.read(currentAccountProvider)?.id ?? 'none', widget.folderPath, s.id);
      final name = MessageStore.safe(s.subject.isEmpty ? 'message' : s.subject);
      final file = File('${dir.path}${MessageStore.sep}$name.eml');
      await file.writeAsString(ref.read(mailServiceProvider).cachedEml(s), flush: true);
      await Share.shareXFiles([XFile(file.path)], text: '$name.eml');
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleStar() async {
    final target = !_flagged;
    try {
      await ref.read(mailServiceProvider).setFlaggedBulk([widget.message], target, folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).markFlaggedBulk({msgKey(widget.message)}, target);
      if (mounted) setState(() {});
    } catch (e) {
      _toast('Ошибка: $e');
    }
  }

  Future<void> _markUnread() async {
    try {
      await ref.read(mailServiceProvider).setSeenBulk([widget.message], false, folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).markSeenBulk({msgKey(widget.message)}, false);
      _closeIfNeeded();
    } catch (e) {
      _toast('Ошибка: $e');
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
      _toast('Ошибка: $e');
    }
  }

  Future<void> _delete() async {
    try {
      await ref.read(mailServiceProvider).removeBulk([widget.message], folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).removeItems({msgKey(widget.message)});
      _closeIfNeeded();
    } catch (e) {
      _toast('Ошибка: $e');
    }
  }

  Future<void> _editDraft() async {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => ComposeScreen(draft: widget.message, folderPath: widget.folderPath)));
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

  List<Widget> _actions() {
    return [
      IconButton(
        tooltip: 'Ответить',
        icon: const Icon(Icons.reply),
        onPressed: _stored == null
            ? null
            : () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => ComposeScreen(original: widget.message, quotedText: _quoted))),
      ),
      IconButton(
        tooltip: 'Переслать',
        icon: const Icon(Icons.forward),
        onPressed: _stored == null
            ? null
            : () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => ComposeScreen(
                        original: widget.message, isForward: true, quotedText: _quoted))),
      ),
      IconButton(
        tooltip: _flagged ? 'Убрать звезду' : 'В избранное',
        icon: Icon(_flagged ? Icons.star : Icons.star_border, color: _flagged ? Colors.amber : null),
        onPressed: _busy ? null : _toggleStar,
      ),
      IconButton(
        tooltip: 'Скачать заново с сервера',
        icon: const Icon(Icons.cloud_download_outlined),
        onPressed: _busy ? null : () => setState(() => _open(true)),
      ),
      PopupMenuButton<String>(
        tooltip: 'Ещё',
        onSelected: (v) {
          if (v == 'share') _shareText();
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
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final content = FutureBuilder<StoredMessage>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError) return Center(child: Text('Ошибка: ${snap.error}'));
        final s = snap.data!;
        final html = s.html;
        return Stack(children: [
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: SelectableText(s.subject, style: Theme.of(context).textTheme.headlineSmall)),
                if (_flagged) const Icon(Icons.star, color: Colors.amber),
              ]),
              const SizedBox(height: 8),
              Text('От: ${s.fromName} <${s.fromEmail}>'),
              Text('Дата: ${s.date}'),
              const SizedBox(height: 6),
              Wrap(spacing: 6, children: [
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(_offline ? Icons.cloud_off : Icons.download_done, size: 16),
                  label: Text(_offline ? 'Из памяти устройства (офлайн)' : 'Сохранено на устройстве',
                      style: const TextStyle(fontSize: 11)),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                      '${s.savedAt.day.toString().padLeft(2, '0')}.${s.savedAt.month.toString().padLeft(2, '0')} '
                      '${s.savedAt.hour.toString().padLeft(2, '0')}:${s.savedAt.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(fontSize: 11)),
                ),
              ]),
              const Divider(height: 24),
              if (html != null && html.trim().isNotEmpty) ...[
                if (_blocked(html))
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(children: [
                      const Icon(Icons.visibility_off_outlined, size: 18),
                      const SizedBox(width: 8),
                      const Expanded(child: Text('Внешние изображения скрыты (защита от трекеров)', style: TextStyle(fontSize: 12))),
                      TextButton(onPressed: () => setState(() => _showImages = true), child: const Text('Показать')),
                    ]),
                  ),
                HtmlWidget(HtmlSanitizer.strip(html, blockRemote: _blocked(html))),
              ] else
                SelectableText(s.plain.isEmpty ? '(пустое письмо)' : s.plain),
              if (s.attachments.isNotEmpty) ...[
                const Divider(height: 32),
                Text('Вложения (${s.attachments.length})', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                ...s.attachments.map((a) => Card(
                      child: ListTile(
                        leading: Icon(a.exists ? Icons.offline_pin : Icons.cloud_download),
                        title: Text(a.fileName, overflow: TextOverflow.ellipsis),
                        subtitle: Text('${_size(a.size)}${a.exists ? " · на устройстве, тап — открыть" : " · будет скачано"}'),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Действия с файлом',
                          onSelected: (v) {
                            if (v == 'open') _openAttachment(a);
                            if (v == 'share') _shareAttachment(a);
                            if (v == 'reveal') _revealInFolder(a);
                          },
                          itemBuilder: (ctx) => [
                            const PopupMenuItem(value: 'open', child: Text('Открыть')),
                            const PopupMenuItem(value: 'share', child: Text('Поделиться')),
                            if (FileOpener.isDesktop)
                              const PopupMenuItem(value: 'reveal', child: Text('Показать в папке')),
                          ],
                        ),
                        onTap: _busy ? null : () => _openAttachment(a),
                      ),
                    )),
              ],
            ]),
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: cs.scrim.withOpacity(0.35),
                child: const Center(child: CircularProgressIndicator()),
              ),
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
      appBar: AppBar(title: Text(widget.titleOverride ?? subjectOf(widget.message)), actions: _actions()),
      body: _themed(content),
    );
  }
}
