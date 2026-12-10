import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_widget_from_html_core/flutter_widget_from_html_core.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/mail_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/rules_providers.dart';
import '../../models/mail_rule.dart';
import '../../models/contact.dart';
import '../../providers/contacts_providers.dart';
import '../../providers/templates_providers.dart';
import '../../services/message_store.dart';
import '../../services/mail_hub.dart';
import '../../services/mime_builder.dart';
import '../../services/html_sanitizer.dart';
import '../../services/file_opener.dart';
import '../../services/mail_dates.dart';
import '../tb_theme.dart';
import '../components/smart_cards.dart';
import '../mail/snooze_actions.dart';
import 'compose_screen.dart';
import 'attachment_viewer_screen.dart';

class MessageViewScreen extends ConsumerStatefulWidget {
  final MimeMessage message;
  final String? folderPath;
  final bool embedded;
  final String? titleOverride;
  const MessageViewScreen({
    super.key,
    required this.message,
    this.folderPath,
    this.embedded = false,
    this.titleOverride,
  });
  @override
  ConsumerState<MessageViewScreen> createState() => _MessageViewScreenState();
}

class _MessageViewScreenState extends ConsumerState<MessageViewScreen> {
  StoredMessage? _stored;
  String? _error;
  bool _busy = false;
  bool _loading = true;
  bool _showImages = false;
  bool _asText = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => _open(false));
  }

  @override
  void didUpdateWidget(covariant MessageViewScreen old) {
    super.didUpdateWidget(old);
    if (msgKey(old.message) != msgKey(widget.message)) {
      _stored = null;
      _error = null;
      _showImages = false;
      _asText = false;
      Future.microtask(() => _open(false));
    }
  }

  Future<void> _open(bool force) async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final s = await ref
          .read(hubProvider)
          .openMessage(widget.message, folderPath: widget.folderPath, forceRefresh: force);
      if (!mounted) return;
      setState(() {
        _stored = s;
        _loading = false;
      });
      ref.read(messagesProvider.notifier).markSeenBulk({msgKey(widget.message)}, true);
      try {
        await ref.read(hubProvider).setSeenBulk([widget.message], true, folderPath: widget.folderPath);
      } catch (_) {}
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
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

  List<OutgoingAttachment> get _cachedFiles => (_stored?.attachments ?? const <StoredAttachment>[])
      .where((a) => a.exists)
      .map((a) => OutgoingAttachment(path: a.path, name: a.fileName, size: a.size ?? 0))
      .toList();

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  void _close() {
    if (widget.embedded) {
      ref.read(selectedMessageProvider.notifier).state = null;
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  String _size(int? b) {
    if (b == null) return '';
    if (b < 1024) return '$b Б';
    if (b < 1048576) return '${(b / 1024).toStringAsFixed(1)} КБ';
    return '${(b / 1048576).toStringAsFixed(1)} МБ';
  }

  bool _previewable(String name) {
    final p = name.toLowerCase().split('.');
    final e = p.length > 1 ? p.last : '';
    return const ['png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'txt', 'csv', 'log', 'json', 'xml', 'eml', 'md']
        .contains(e);
  }

  Future<void> _tapAttachment(StoredAttachment a) async {
    setState(() => _busy = true);
    try {
      final path = await ref
          .read(hubProvider)
          .ensureAttachmentFile(widget.message, a, folderPath: widget.folderPath);
      if (!mounted) return;
      if (_previewable(a.fileName)) {
        await Navigator.push(context,
            MaterialPageRoute(builder: (_) => AttachmentViewerScreen(path: path, name: a.fileName)));
      } else {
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
      }
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareAttachment(StoredAttachment a) async {
    try {
      final path = await ref
          .read(hubProvider)
          .ensureAttachmentFile(widget.message, a, folderPath: widget.folderPath);
      await Share.shareXFiles([XFile(path)], text: a.fileName);
    } catch (e) {
      _toast('Ошибка: $e');
    }
  }

  Future<void> _shareText() async {
    final s = _stored;
    if (s == null) return;
    await Share.share('${s.subject}\n\n${s.plain.isNotEmpty ? s.plain : (s.html ?? '')}');
  }

  Future<void> _print() async {
    final st = _stored;
    if (st == null) return;
    final body = (st.html ?? '').trim().isNotEmpty
        ? st.html!
        : '<pre style="white-space:pre-wrap;font-family:sans-serif">${st.plain.replaceAll('<', '&lt;')}</pre>';
    final html = '<!doctype html><html><head><meta charset="utf-8"><title>${st.subject}</title>'
        '<style>body{font-family:sans-serif;margin:32px;color:#111}'
        'h1{font-size:20px;margin:0 0 6px}.meta{color:#555;font-size:12px;margin-bottom:18px}'
        'hr{border:none;border-top:1px solid #ddd;margin:16px 0}</style></head><body>'
        '<h1>${st.subject}</h1>'
        '<div class="meta">От: ${st.fromName} &lt;${st.fromEmail}&gt;<br>Дата: ${st.date}</div><hr>'
        '$body</body></html>';
    try {
      final dir = await Directory.systemTemp.createTemp('nexusmail_print');
      final f = File('${dir.path}${Platform.pathSeparator}message.html');
      await f.writeAsString(html, flush: true);
      final err = await FileOpener.open(f.path);
      if (err != null) _toast('Не удалось открыть: $err');
    } catch (e) {
      _toast('Ошибка печати: $e');
    }
  }

  Future<void> _exportEml() async {
    final s = _stored;
    if (s == null) return;
    try {
      final dir = await MessageStore.dirFor(
          accountOf(widget.message) ?? ref.read(currentAccountProvider)?.id ?? 'none',
          widget.folderPath,
          s.id);
      final name = MessageStore.safe(s.subject.isEmpty ? 'message' : s.subject);
      final file = File('${dir.path}${MessageStore.sep}$name.eml');
      await file.writeAsString(ref.read(mailServiceProvider).cachedEml(s), flush: true);
      await Share.shareXFiles([XFile(file.path)], text: '$name.eml');
    } catch (e) {
      _toast('Ошибка: $e');
    }
  }

  Future<void> _toggleStar() async {
    try {
      await ref.read(hubProvider).setFlaggedBulk([widget.message], !_flagged, folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).markFlaggedBulk({msgKey(widget.message)}, !_flagged);
      if (mounted) setState(() {});
    } catch (e) {
      _toast('Ошибка: $e');
    }
  }

  Future<void> _markUnread() async {
    try {
      await ref.read(hubProvider).setSeenBulk([widget.message], false, folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).markSeenBulk({msgKey(widget.message)}, false);
      _close();
    } catch (e) {
      _toast('Ошибка: $e');
    }
  }

  Future<void> _move() async {
    final folders = ref.read(foldersProvider).asData?.value ?? const <Mailbox>[];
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
      await ref.read(hubProvider).moveBulk([widget.message], target, folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).removeItems({msgKey(widget.message)});
      _close();
    } catch (e) {
      _toast('Ошибка: $e');
    }
  }

  Future<void> _delete() async {
    try {
      await ref.read(hubProvider).removeBulk([widget.message], folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).removeItems({msgKey(widget.message)});
      _close();
    } catch (e) {
      _toast('Ошибка: $e');
    }
  }


  Future<void> _unsubscribe() async {
    final raw = _stored?.unsubscribe ?? '';
    if (raw.isEmpty) { _toast('Письмо не содержит адреса отписки'); return; }
    final mail = RegExp(r'<mailto:([^>]+)>', caseSensitive: false).firstMatch(raw);
    final link = RegExp(r'<(https?://[^>]+)>', caseSensitive: false).firstMatch(raw);
    if (mail != null) {
      final addr = mail.group(1)!.split('?').first;
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(
        initialTo: addr, initialBody: 'unsubscribe', quotedText: '')));
      return;
    }
    if (link != null) {
      await launchUrl(Uri.parse(link.group(1)!), mode: LaunchMode.externalApplication);
      return;
    }
    _toast('Не удалось разобрать адрес отписки');
  }

  Future<void> _senderMenu() async {
    final s = _stored;
    if (s == null) return;
    final v = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(padding: const EdgeInsets.all(14), child: Text(s.fromEmail, style: const TextStyle(fontWeight: FontWeight.bold))),
        ListTile(leading: const Icon(Icons.filter_alt_outlined), title: const Text('Все письма этого отправителя'),
            onTap: () => Navigator.pop(ctx, 'filter')),
        ListTile(leading: const Icon(Icons.person_add_alt), title: const Text('Добавить в адресную книгу'),
            onTap: () => Navigator.pop(ctx, 'contact')),
        ListTile(leading: const Icon(Icons.block), title: const Text('Правило: письма отправителя — в спам'),
            onTap: () => Navigator.pop(ctx, 'block')),
        const SizedBox(height: 8),
      ])),
    );
    if (v == null || !mounted) return;
    if (v == 'filter') {
      ref.read(unifiedProvider.notifier).state = true;
      ref.read(searchQueryProvider.notifier).state = s.fromEmail;
      _toast('Показаны письма отправителя');
    }
    if (v == 'contact') {
      await ref.read(contactsProvider.notifier).upsert(Contact(
        id: 'c_${DateTime.now().microsecondsSinceEpoch}', name: s.fromName, email: s.fromEmail,
        source: 'mail', updatedAt: DateTime.now()));
      _toast('Контакт сохранён');
    }
    if (v == 'block') {
      await ref.read(rulesProvider.notifier).upsert(MailRule(
        id: 'r_${DateTime.now().microsecondsSinceEpoch}',
        field: 'from', contains: s.fromEmail, action: 'delete'));
      _toast('Правило создано: письма отправителя будут удаляться');
    }
  }

  Widget _tbAction(BuildContext context, IconData icon, String label, VoidCallback? onTap, {bool danger = false}) {
    final c = danger ? Tb.danger : Tb.text(context);
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: Row(children: [
            Icon(icon, size: 15, color: onTap == null ? Tb.muted(context) : c),
            const SizedBox(width: 5),
            Text(label, style: TextStyle(fontSize: 12, color: onTap == null ? Tb.muted(context) : c)),
          ]),
        ),
      ),
    );
  }

  Future<void> _toFolder(String kind) async {
    final folders = ref.read(foldersProvider).asData?.value ?? const <Mailbox>[];
    Mailbox? target;
    for (final f in folders) {
      final l = f.path.toLowerCase();
      if (kind == 'arch' && l.contains('arch')) { target = f; break; }
      if (kind == 'junk' && (l.contains('junk') || l.contains('spam') || l.contains('спам'))) { target = f; break; }
    }
    if (target == null) { _toast('Папка не найдена на сервере'); return; }
    try {
      await ref.read(hubProvider).moveBulk([widget.message], target, folderPath: widget.folderPath);
      ref.read(messagesProvider.notifier).removeItems({msgKey(widget.message)});
      _close();
    } catch (e) { _toast('Ошибка: $e'); }
  }

  Widget _errorView(ColorScheme cs) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.error_outline, color: cs.error, size: 40),
          const SizedBox(height: 12),
          SelectableText(_error ?? 'Неизвестная ошибка', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
            FilledButton.icon(
              onPressed: () => _open(true),
              icon: const Icon(Icons.refresh),
              label: const Text('Загрузить с сервера'),
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() => _asText = true),
              icon: const Icon(Icons.article_outlined),
              label: const Text('Показать как текст'),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _body(StoredMessage s, bool blockSetting, bool renderHtml, ColorScheme cs) {
    final html = s.html ?? '';
    final plain = s.plain;
    final useHtml = renderHtml && !_asText && html.trim().isNotEmpty;
    final trusted = ref.watch(settingsProvider.select((e) => e.trustContactsImages)) &&
        ref.read(contactsProvider).any((c) => c.email.toLowerCase() == s.fromEmail.toLowerCase());
    final blocked = useHtml && blockSetting && !_showImages && !trusted && HtmlSanitizer.hasRemoteImages(html);
    final textFallback = plain.isNotEmpty ? plain : (html.isNotEmpty ? HtmlSanitizer.strip(html, blockRemote: true).replaceAll(RegExp(r'<[^>]*>'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim() : '');

    return Scrollbar(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Tb.pane(context),
              border: Border.all(color: Tb.border(context)),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: SelectableText(s.subject,
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                ),
                IconButton(
                  tooltip: _flagged ? 'Убрать звезду' : 'Пометить звездой',
                  iconSize: 18,
                  icon: Icon(_flagged ? Icons.star : Icons.star_border,
                      color: _flagged ? Tb.star : Tb.muted(context)),
                  onPressed: _toggleStar,
                ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: Tb.accent(context),
                  child: Text(
                      (s.fromName.isNotEmpty ? s.fromName : (s.fromEmail.isNotEmpty ? s.fromEmail : '?')).substring(0, 1).toUpperCase(),
                      style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    InkWell(
                      onTap: _senderMenu,
                      child: Text(s.fromName.isEmpty ? s.fromEmail : s.fromName,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                    Text(s.fromEmail,
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: Tb.muted(context))),
                  ]),
                ),
                const SizedBox(width: 8),
                Text(s.date, style: TextStyle(fontSize: 11.5, color: Tb.muted(context))),
              ]),
              const SizedBox(height: 6),
              Text('Кому: ${ref.read(currentAccountProvider)?.email ?? ''}',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: Tb.muted(context))),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: Tb.success.withValues(alpha: .14),
                    border: Border.all(color: Tb.success.withValues(alpha: .5)),
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: Text('Сохранено ${MailDates.full(s.savedAt)}',
                      style: const TextStyle(fontSize: 10.5)),
                ),
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(useHtml ? Icons.article_outlined : Icons.html, size: 14),
                  label: Text(useHtml ? 'Простой текст' : 'HTML', style: const TextStyle(fontSize: 10.5)),
                  onPressed: () => setState(() => _asText = !_asText),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 14),
          if (blocked)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: cs.secondaryContainer, borderRadius: BorderRadius.circular(12)),
              child: Row(children: [
                const Icon(Icons.visibility_off_outlined, size: 18),
                const SizedBox(width: 8),
                const Expanded(child: Text('Внешние изображения скрыты', style: TextStyle(fontSize: 12))),
                TextButton(onPressed: () => setState(() => _showImages = true), child: const Text('Показать')),
              ]),
            ),
          if (useHtml)
            HtmlWidget(HtmlSanitizer.strip(html, blockRemote: blocked))
          else
            SelectableText(textFallback.isEmpty ? '(пустое письмо)' : textFallback),
          SmartCards(stored: s),
          if (s.attachments.isNotEmpty) ...[
            const Divider(height: 32),
            Text('Вложения (${s.attachments.length})', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            ...s.attachments.map((a) => Card(
                  child: ListTile(
                    leading: Icon(a.exists ? Icons.offline_pin : Icons.cloud_download),
                    title: Text(a.fileName, overflow: TextOverflow.ellipsis),
                    subtitle: Text('${_size(a.size)}${a.exists ? " · на устройстве" : ""}'),
                    onTap: _busy ? null : () => _tapAttachment(a),
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'open') _tapAttachment(a);
                        if (v == 'share') _shareAttachment(a);
                        if (v == 'external') {
                          FileOpener.open(a.path).then((e) {
                            if (e != null) _toast('Не удалось открыть: $e');
                          });
                        }
                        if (v == 'reveal') {
                          FileOpener.reveal(a.path).then((e) {
                            if (e != null) _toast('Не удалось показать: $e');
                          });
                        }
                      },
                      itemBuilder: (ctx) => const [
                        PopupMenuItem(value: 'open', child: Text('Просмотр / открыть')),
                        PopupMenuItem(value: 'external', child: Text('Во внешней программе')),
                        PopupMenuItem(value: 'share', child: Text('Поделиться')),
                        PopupMenuItem(value: 'reveal', child: Text('Показать в папке')),
                      ],
                    ),
                  ),
                )),
          ],
          const SizedBox(height: 24),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final blockSetting = ref.watch(settingsProvider.select((s) => s.blockRemoteImages));
    final renderHtml = ref.watch(settingsProvider.select((s) => s.renderHtml));
    final readerMode = ref.watch(settingsProvider.select((s) => s.readerThemeMode));
    final cs = Theme.of(context).colorScheme;

    Widget content;
    if (_error != null && _stored == null) {
      content = _errorView(cs);
    } else if (_stored == null) {
      content = const Center(child: CircularProgressIndicator());
    } else {
      content = _body(_stored!, blockSetting, renderHtml, cs);
    }

    if (_loading && _stored != null) {
      content = Stack(children: [
        content,
        const Positioned(
            top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 2)),
      ]);
    }

    if (readerMode != ThemeMode.system) {
      final data = ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2F6BFF),
          brightness: readerMode == ThemeMode.dark ? Brightness.dark : Brightness.light,
        ),
        useMaterial3: true,
      );
      content = Theme(
        data: data,
        child: ColoredBox(
          color: data.colorScheme.surface,
          child: DefaultTextStyle(
            style: (data.textTheme.bodyMedium ?? const TextStyle())
                .copyWith(color: data.colorScheme.onSurface),
            child: content,
          ),
        ),
      );
    }

    if (_busy) {
      content = Stack(children: [
        content,
        const Positioned.fill(
          child: ColoredBox(color: Colors.black26, child: Center(child: CircularProgressIndicator())),
        ),
      ]);
    }

    final toolbar = Container(
      color: Tb.pane(context),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          _tbAction(context, Icons.reply, 'Ответить', _stored == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(original: widget.message, quotedText: _quoted)))),
          _tbAction(context, Icons.reply_all, 'Ответить всем', _stored == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(original: widget.message, quotedText: _quoted, initialReplyAll: true)))),
          _tbAction(context, Icons.forward, 'Переслать', _stored == null ? null : () => Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(original: widget.message, isForward: true, quotedText: _quoted, initialAttachments: _cachedFiles)))),
          _tbAction(context, Icons.archive_outlined, 'Архив', () => _toFolder('arch')),
          _tbAction(context, Icons.report_outlined, 'Спам', () => _toFolder('junk')),
          _tbAction(context, Icons.delete_outline, 'Удалить', _delete, danger: true),
          _tbAction(context, Icons.cloud_download_outlined, 'Обновить', () => _open(true)),
          _tbAction(context, Icons.snooze, 'Отложить', () => snoozeMessage(context, ref, widget.message, folder: widget.folderPath)),
          if ((_stored?.unsubscribe ?? '').isNotEmpty)
            _tbAction(context, Icons.unsubscribe_outlined, 'Отписаться', _unsubscribe),
          PopupMenuButton<String>(
            tooltip: 'Ещё',
            color: Tb.surface(context),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
              side: BorderSide(color: Tb.border(context)),
            ),
            onSelected: (v) {
              if (v == 'unread') _markUnread();
              if (v == 'move') _move();
              if (v == 'share') _shareText();
              if (v == 'eml') _exportEml();
              if (v == 'print') _print();
              if (v == 'text') setState(() => _asText = !_asText);
              if (v == 'quick') {
                final list = ref.read(templatesProvider);
                if (list.isEmpty) { _toast('Шаблонов нет — добавьте в настройках'); return; }
                showModalBottomSheet(
                  context: context,
                  builder: (ctx) => SafeArea(
                    child: ListView(shrinkWrap: true, children: [
                      const Padding(padding: EdgeInsets.all(14), child: Text('Быстрый ответ', style: TextStyle(fontWeight: FontWeight.bold))),
                      for (final t in list)
                        ListTile(
                          leading: const Icon(Icons.bolt_outlined),
                          title: Text(t.title),
                          subtitle: Text(t.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                          onTap: () {
                            Navigator.pop(ctx);
                            Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(
                              original: widget.message, quotedText: _quoted, initialBody: t.text)));
                          },
                        ),
                    ]),
                  ),
                );
              }
              if (v == 'edit') {
                Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(draft: widget.message, folderPath: widget.folderPath)));
              }
            },
            itemBuilder: (ctx) => [
              if (_isDraft) const PopupMenuItem(value: 'edit', child: Text('Редактировать черновик')),
              PopupMenuItem(value: 'text', child: Text(_asText ? 'Показать HTML' : 'Показать как текст')),
              const PopupMenuItem(value: 'quick', child: Text('Быстрый ответ шаблоном')),
              const PopupMenuItem(value: 'unread', child: Text('Отметить непрочитанным')),
              const PopupMenuItem(value: 'move', child: Text('Переместить в папку…')),
              const PopupMenuItem(value: 'share', child: Text('Поделиться текстом')),
              const PopupMenuItem(value: 'eml', child: Text('Сохранить как .eml')),
              const PopupMenuItem(value: 'print', child: Text('Печать письма')),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Row(children: [
                Icon(Icons.more_horiz, size: 15, color: Tb.text(context)),
                const SizedBox(width: 5),
                Text('Ещё', style: TextStyle(fontSize: 12, color: Tb.text(context))),
              ]),
            ),
          ),
        ]),
      ),
    );



    if (widget.embedded) {
      return Column(children: [
        toolbar,
        Divider(height: 1, color: Tb.border(context)),
        Expanded(child: content),
      ]);
    }

    return Scaffold(
      appBar: AppBar(title: Text(widget.titleOverride ?? subjectOf(widget.message))),
      body: Column(children: [toolbar, Divider(height: 1, color: Tb.border(context)), Expanded(child: content)]),
    );
  }
}
