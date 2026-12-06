import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../../providers/mail_providers.dart';

class ComposeScreen extends ConsumerStatefulWidget {
  final MimeMessage? original;
  final bool isForward;
  const ComposeScreen({super.key, this.original, this.isForward = false});
  @override
  ConsumerState<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends ConsumerState<ComposeScreen> {
  final _to = TextEditingController();
  final _subject = TextEditingController();
  final _body = TextEditingController();
  bool _sending = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final o = widget.original;
    if (o != null) {
      final subj = subjectOf(o);
      if (widget.isForward) {
        _subject.text = MessageBuilder.createForwardSubject(subj);
      } else {
        _subject.text = MessageBuilder.createReplySubject(subj);
        _to.text = senderOf(o)?.email ?? '';
      }
    }
  }

  String get _title {
    if (widget.original == null) return 'Новое письмо';
    return widget.isForward ? 'Переслать' : 'Ответить';
  }

  Future<void> _saveDraft() async {
    setState(() => _saving = true);
    try {
      await ref.read(mailServiceProvider).saveDraft(to: _to.text, subject: _subject.text, body: _body.text);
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
    final service = ref.read(mailServiceProvider);
    final needTo = widget.original == null || widget.isForward;
    if (needTo && _to.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Укажите получателя')));
      return;
    }
    setState(() => _sending = true);
    try {
      if (widget.original != null && !widget.isForward) {
        await service.sendReply(original: widget.original!, body: _body.text);
      } else if (widget.original != null && widget.isForward) {
        await service.sendForward(original: widget.original!, to: _to.text.trim(), body: _body.text);
      } else {
        await service.sendEmail(to: _to.text.trim(), subject: _subject.text, body: _body.text);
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
    return Scaffold(
      appBar: AppBar(
        title: Text(_title),
        actions: [
          IconButton(
            tooltip: 'Сохранить черновик',
            icon: _saving
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_outlined),
            onPressed: (_sending || _saving) ? null : _saveDraft,
          ),
          IconButton(
            tooltip: 'Отправить',
            icon: _sending
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send),
            onPressed: (_sending || _saving) ? null : _send,
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          TextField(controller: _to, decoration: const InputDecoration(labelText: 'Кому', border: OutlineInputBorder())),
          const SizedBox(height: 12),
          TextField(controller: _subject, decoration: const InputDecoration(labelText: 'Тема', border: OutlineInputBorder())),
          const SizedBox(height: 12),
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
    _to.dispose();
    _subject.dispose();
    _body.dispose();
    super.dispose();
  }
}
