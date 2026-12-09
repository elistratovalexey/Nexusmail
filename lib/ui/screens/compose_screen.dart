import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../services/draft_autosave.dart';
import '../../services/mail_dates.dart';
import '../components/recipient_field.dart';
import 'package:file_selector/file_selector.dart';
import '../../services/mime_builder.dart';
import 'package:enough_mail/enough_mail.dart';
import '../../providers/mail_providers.dart';
import '../../providers/outbox_providers.dart';
import '../../providers/templates_providers.dart';
import '../../models/quick_template.dart';
import '../../providers/settings_providers.dart';
import '../../models/contact.dart';
import 'contact_picker_screen.dart';

class ComposeScreen extends ConsumerStatefulWidget {
  final MimeMessage? original;
  final MimeMessage? draft;
  final bool isForward;
  final String? folderPath;
  final String? quotedText;
  final String? initialTo;
  final bool initialReplyAll;
  final String? initialBody;
  final List<OutgoingAttachment> initialAttachments;
  const ComposeScreen({super.key, this.original, this.draft, this.isForward = false, this.folderPath, this.quotedText, this.initialTo, this.initialAttachments = const [], this.initialReplyAll = false, this.initialBody});
  @override
  ConsumerState<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends ConsumerState<ComposeScreen> {
  final _to = TextEditingController();
  final _cc = TextEditingController();
  final _bcc = TextEditingController();
  final _subject = TextEditingController();
  final _body = TextEditingController();
  bool _sending = false;
  bool _saving = false;
  bool _showCopies = false;
  late bool _replyAll = widget.initialReplyAll;
  Timer? _autosave;
  late final List<OutgoingAttachment> _files = [...widget.initialAttachments];

  String _join(List<MailAddress>? list) =>
      (list ?? []).map((e) => e.email).where((e) => e.isNotEmpty).join(', ');

  @override
  void initState() {
    super.initState();
    if (widget.original == null && widget.draft == null && (widget.initialBody ?? '').isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final saved = await DraftAutosave.load();
        if (saved == null || !mounted) return;
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Найден несохранённый черновик'),
            content: Text('Кому: ${saved['to'] ?? ''}\nТема: ${saved['subject'] ?? ''}'),
            actions: [
              TextButton(onPressed: () { DraftAutosave.clear(); Navigator.pop(ctx, false); }, child: const Text('Удалить')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Восстановить')),
            ],
          ),
        );
        if (ok == true && mounted) {
          setState(() {
            _to.text = saved['to'] ?? '';
            _cc.text = saved['cc'] ?? '';
            _bcc.text = saved['bcc'] ?? '';
            _subject.text = saved['subject'] ?? '';
            _body.text = saved['body'] ?? '';
          });
        }
      });
    }
    if ((widget.initialTo ?? '').isNotEmpty) _to.text = widget.initialTo!;
    if ((widget.initialBody ?? '').isNotEmpty) {
      _body.text = '${widget.initialBody}\n';
    }
    final acc = ref.read(currentAccountProvider);
    final sig = (acc?.signature.trim().isNotEmpty ?? false)
        ? acc!.signature.trim()
        : ref.read(settingsProvider).signature.trim();
    final sigBlock = sig.isEmpty ? '' : '\n\n-- \n$sig';
    final d = widget.draft;
    final o = widget.original;
    if (d != null) {
      _to.text = _join(d.to);
      _cc.text = _join(d.cc);
      _bcc.text = _join(d.bcc);
      _subject.text = subjectOf(d);
      _body.text = d.decodeTextPlainPart() ?? '';
      _showCopies = _cc.text.isNotEmpty || _bcc.text.isNotEmpty;
    } else if (o != null) {
      final subj = subjectOf(o);
      if (widget.isForward) {
        _subject.text = MessageBuilder.createForwardSubject(subj);
      } else {
        _subject.text = MessageBuilder.createReplySubject(subj);
        _to.text = senderOf(o)?.email ?? '';
      }
      _body.text = sigBlock;
    } else {
      _body.text = sigBlock;
    }
  }

  String get _title {
    if (widget.draft != null) return 'Черновик';
    if (widget.original == null) return 'Новое письмо';
    return widget.isForward ? 'Переслать' : 'Ответить';
  }

  bool get _isReply => widget.original != null && !widget.isForward && widget.draft == null;

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _sendLater() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: now.add(const Duration(days: 1)),
        firstDate: now, lastDate: now.add(const Duration(days: 365)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
    if (!mounted) return;
    final when = DateTime(d.year, d.month, d.day, t?.hour ?? 9, t?.minute ?? 0);
    final acc = ref.read(currentAccountProvider);
    if (acc == null) { _toast('Нет активного аккаунта'); return; }
    final quoted = widget.quotedText ?? '';
    await ref.read(outboxProvider.notifier).add(
      accountId: acc.id,
      from: MailAddress(acc.name, acc.email),
      to: _to.text, cc: _cc.text, bcc: _bcc.text,
      subject: _subject.text,
      body: quoted.isEmpty ? _body.text : '${_body.text}\n\n$quoted',
      attachments: _files,
      sendAfter: when,
    );
    await DraftAutosave.clear();
    if (!mounted) return;
    _toast('Запланировано на ${MailDates.full(when)}');
    Navigator.pop(context);
  }

  Future<void> _pickTemplate() async {
    final list = ref.read(templatesProvider);
    if (list.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Шаблонов нет — добавьте их в настройках')));
      return;
    }
    final t = await showModalBottomSheet<QuickTemplate>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Выберите шаблон', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            for (final e in list)
              ListTile(
                leading: const Icon(Icons.bolt_outlined),
                title: Text(e.title),
                subtitle: Text(e.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                onTap: () => Navigator.pop(ctx, e),
              ),
          ],
        ),
      ),
    );
    if (t == null) return;
    final text = _body.text;
    final sel = _body.selection;
    final pos = (sel.baseOffset >= 0 && sel.baseOffset <= text.length) ? sel.baseOffset : text.length;
    final next = text.substring(0, pos) + t.text + text.substring(pos);
    setState(() {
      _body.text = next;
      _body.selection = TextSelection.collapsed(offset: pos + t.text.length);
    });
  }

  Future<void> _pick() async {
    final picked = await openFiles();
    if (picked.isEmpty) return;
    final add = <OutgoingAttachment>[];
    for (final x in picked) {
      final len = await x.length();
      add.add(OutgoingAttachment(path: x.path, name: x.name, size: len));
    }
    final danger = add.where((f) => RegExp(r'\.(exe|scr|bat|cmd|js|vbs|com|pif|jar)\$', caseSensitive: false).hasMatch(f.name)).toList();
    final total = add.fold<int>(0, (a, b) => a + b.size);
    if (danger.isNotEmpty && mounted) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Опасное вложение'),
          content: Text('Файлы этого типа часто блокируются почтой: ${danger.map((e) => e.name).join(', ')}'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Убрать')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Всё равно прикрепить')),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    if (total > 20 * 1024 * 1024 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Вложения больше 20 МБ — письмо может не дойти')));
    }
    if (mounted) setState(() => _files.addAll(add));
  }

  String _sz(int b) {
    if (b < 1024) return '$b Б';
    if (b < 1048576) return '${(b / 1024).toStringAsFixed(1)} КБ';
    return '${(b / 1048576).toStringAsFixed(1)} МБ';
  }

  void _scheduleAutosave() {
    if (widget.draft != null) return;
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 1200), () {
      DraftAutosave.save({
        'to': _to.text, 'cc': _cc.text, 'bcc': _bcc.text,
        'subject': _subject.text, 'body': _body.text,
      });
    });
  }

  Future<void> _pickContacts(TextEditingController target) async {
    final picked = await Navigator.push<List<Contact>>(
        context, MaterialPageRoute(builder: (_) => const ContactPickerScreen()));
    if (picked == null || picked.isEmpty) return;
    final existing = target.text.trim();
    final add = picked.map((c) => c.email).join(', ');
    setState(() => target.text = existing.isEmpty ? add : '$existing, $add');
  }

  Future<void> _saveDraft() async {
    setState(() => _saving = true);
    try {
      final service = ref.read(mailServiceProvider);
      if (_files.isNotEmpty) {
                  await service.saveComposedDraft(to: _to.text, cc: _cc.text, bcc: _bcc.text, subject: _subject.text, body: _body.text, attachments: _files);
                } else {
                  await service.saveDraft(to: _to.text, cc: _cc.text, bcc: _bcc.text, subject: _subject.text, body: _body.text);
                }
      if (widget.draft != null) {
        await service.deleteDraft(widget.draft!, folderPath: widget.folderPath);
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Черновик сохранён')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _send() async {
    if (_subject.text.trim().isEmpty) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Отправить без темы?'),
          content: const Text('Письмо без темы хуже находится в почте получателя.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Вернуться')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Отправить')),
          ],
        ),
      );
      if (go != true || !mounted) return;
    }
    if (_files.isEmpty &&
        RegExp(r'вложен|прикреп|прилаг|во вложении|attach|файл|скан|документ', caseSensitive: false)
            .hasMatch(_body.text)) {
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Похоже, вы забыли вложение'),
          content: const Text('В тексте упоминается файл, но ничего не прикреплено.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Прикрепить')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Отправить так')),
          ],
        ),
      );
      if (go != true) { if (mounted) await _pick(); return; }
    }

    final service = ref.read(mailServiceProvider);
    final needTo = !_isReply;
    if (needTo && _to.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Укажите получателя')));
      return;
    }
    if (!service.isConnected) {
      final acc = ref.read(currentAccountProvider);
      if (acc == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Нет активного аккаунта')));
        return;
      }
      final quoted = widget.quotedText ?? '';
      final bodyText = quoted.isEmpty ? _body.text : '${_body.text}\n\n$quoted';
      var toText = _to.text.trim();
      if (toText.isEmpty && widget.original != null) {
        toText = senderOf(widget.original!)?.email ?? '';
      }
      if (toText.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Укажите получателя')));
        return;
      }
      await ref.read(outboxProvider.notifier).add(
        accountId: acc.id,
        from: MailAddress(acc.name, acc.email),
        to: toText,
        cc: _cc.text,
        bcc: _bcc.text,
        subject: _subject.text,
        body: bodyText,
        attachments: _files,
        inReplyTo: widget.original?.envelope?.messageId,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Нет сети — письмо в «Исходящих»')));
        Navigator.pop(context);
      }
      return;
    }
    setState(() => _sending = true);
    try {
      if (_files.isNotEmpty) {
        final quoted = widget.quotedText ?? '';
        final bodyText = quoted.isEmpty ? _body.text : '${_body.text}\n\n$quoted';
        var toText = _to.text.trim();
        if (toText.isEmpty && widget.original != null) {
          toText = senderOf(widget.original!)?.email ?? '';
        }
        if (toText.isEmpty) throw Exception('Укажите получателя');
        await service.sendComposed(
          to: toText,
          cc: _cc.text,
          bcc: _bcc.text,
          subject: _subject.text,
          body: bodyText,
          attachments: _files,
          inReplyTo: widget.original?.envelope?.messageId,
        );
        if (widget.draft != null) {
          await service.deleteDraft(widget.draft!, folderPath: widget.folderPath);
        }
      } else if (_isReply) {
        await service.sendReply(original: widget.original!, body: _body.text, replyAll: _replyAll, quotedText: widget.quotedText);
      } else if (widget.original != null && widget.isForward) {
        await service.sendForward(
            original: widget.original!, to: _to.text, cc: _cc.text, bcc: _bcc.text, body: _body.text, quotedText: widget.quotedText);
      } else {
        await service.sendEmail(
            to: _to.text, cc: _cc.text, bcc: _bcc.text, subject: _subject.text, body: _body.text);
        if (widget.draft != null) {
          await service.deleteDraft(widget.draft!, folderPath: widget.folderPath);
        }
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Письмо отправлено')));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _sending || _saving;
    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [
          IconButton(
            tooltip: 'Отправить позже',
            icon: const Icon(Icons.schedule_send_outlined),
            onPressed: busy ? null : _sendLater,
          ),
          IconButton(
            tooltip: 'Шаблоны',
            icon: const Icon(Icons.bolt_outlined),
            onPressed: busy ? null : _pickTemplate,
          ),
          IconButton(
            tooltip: 'Прикрепить файлы',
            icon: const Icon(Icons.attach_file),
            onPressed: busy ? null : _pick,
          ),
          IconButton(
            tooltip: 'Сохранить черновик',
            icon: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            onPressed: busy ? null : _saveDraft,
          ),
          IconButton(
            tooltip: 'Отправить',
            icon: _sending
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send),
            onPressed: busy ? null : _send,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          RecipientField(controller: _to, label: 'Кому', onBook: () => _pickContacts(_to), onChanged: (_) => _scheduleAutosave()),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() => _showCopies = !_showCopies),
              icon: Icon(_showCopies ? Icons.expand_less : Icons.expand_more),
              label: Text(_showCopies ? 'Скрыть копии' : 'Копия / скрытая копия'),
            ),
          ),
          if (_showCopies) ...[
            RecipientField(controller: _cc, label: 'Копия (CC)', onBook: () => _pickContacts(_cc), onChanged: (_) => _scheduleAutosave()),
            const SizedBox(height: 12),
            RecipientField(controller: _bcc, label: 'Скрытая копия (BCC)', onBook: () => _pickContacts(_bcc), onChanged: (_) => _scheduleAutosave()),
            const SizedBox(height: 12),
          ],
          if (_isReply)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Ответить всем'),
              subtitle: const Text('Включить всех получателей оригинала'),
              value: _replyAll,
              onChanged: (v) => setState(() => _replyAll = v),
            ),
          TextField(controller: _subject, onChanged: (_) => _scheduleAutosave(), decoration: const InputDecoration(labelText: 'Тема', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          if (_files.isNotEmpty) ...[
            Align(alignment: Alignment.centerLeft, child: Text('Вложения: ${_files.length}', style: const TextStyle(fontSize: 12, color: Colors.grey))),
            const SizedBox(height: 6),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: _files.map((f) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InputChip(
                    avatar: const Icon(Icons.insert_drive_file, size: 16),
                    label: Text('${f.name} · ${_sz(f.size)}'),
                    onDeleted: () => setState(() => _files.remove(f)),
                  ),
                )).toList(),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Expanded(
            child: TextField(
              controller: _body,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              decoration: const InputDecoration(labelText: 'Текст письма', border: OutlineInputBorder(), alignLabelWithHint: true),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  void dispose() {
    _autosave?.cancel();
    _to.dispose();
    _cc.dispose();
    _bcc.dispose();
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }
}
