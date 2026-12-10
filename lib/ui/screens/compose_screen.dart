import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:file_selector/file_selector.dart';
import '../../models/account.dart';
import '../../models/contact.dart';
import '../../models/quick_template.dart';
import '../../providers/mail_providers.dart';
import '../../providers/outbox_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/templates_providers.dart';
import '../../services/draft_autosave.dart';
import '../../services/mail_dates.dart';
import '../../services/mime_builder.dart';
import '../components/recipient_field.dart';
import 'contact_picker_screen.dart';

class ComposeScreen extends ConsumerStatefulWidget {
  final MimeMessage? original;
  final bool isForward;
  final MimeMessage? draft;
  final String? folderPath;
  final String? quotedText;
  final String? initialTo;
  final List<OutgoingAttachment> initialAttachments;
  final bool initialReplyAll;
  final String? initialBody;

  const ComposeScreen({
    super.key,
    this.original,
    this.isForward = false,
    this.draft,
    this.folderPath,
    this.quotedText,
    this.initialTo,
    this.initialAttachments = const [],
    this.initialReplyAll = false,
    this.initialBody,
  });

  @override
  ConsumerState<ComposeScreen> createState() => _ComposeScreenState();
}

class _ComposeScreenState extends ConsumerState<ComposeScreen> {
  final _form = GlobalKey<FormState>();
  final _to = TextEditingController();
  final _cc = TextEditingController();
  final _bcc = TextEditingController();
  final _subject = TextEditingController();
  final _body = TextEditingController();

  late bool _replyAll = widget.initialReplyAll;
  late final List<OutgoingAttachment> _files = [...widget.initialAttachments];
  NexusMailAccount? _from;
  bool _sending = false;
  Timer? _autosave;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final acc = ref.read(currentAccountProvider);
    _from = acc;
    final sig = (acc?.signature.trim().isNotEmpty ?? false)
        ? acc!.signature.trim()
        : ref.read(settingsProvider).signature.trim();

    if (widget.draft != null) {
      try {
        final st = await ref.read(hubProvider).openMessage(widget.draft!, folderPath: widget.folderPath);
        _subject.text = st.subject;
        _body.text = st.plain;
      } catch (_) {}
    } else if (widget.original != null) {
      final o = widget.original!;
      final subj = subjectOf(o);
      final prefix = widget.isForward ? 'Fwd: ' : 'Re: ';
      _subject.text = subj.toLowerCase().startsWith(prefix.toLowerCase().trim())
          ? subj
          : '$prefix$subj';
      if (!widget.isForward) {
        _to.text = senderOf(o)?.email ?? '';
        if (_replyAll) {
          final me = (acc?.email ?? '').toLowerCase();
          final extra = <String>{};
          for (final a in [...(o.to ?? const <MailAddress>[]), ...(o.cc ?? const <MailAddress>[])]) {
            if (a.email.toLowerCase() != me && a.email.toLowerCase() != _to.text.toLowerCase()) {
              extra.add(a.email);
            }
          }
          _cc.text = extra.join(', ');
        }
      }
    }

    if ((widget.initialTo ?? '').isNotEmpty) _to.text = widget.initialTo!;
    if ((widget.initialBody ?? '').isNotEmpty) _body.text = '${widget.initialBody}\n';
    if (sig.isNotEmpty && widget.draft == null) {
      _body.text = '${_body.text}\n\n-- \n$sig';
    }
    if (mounted) setState(() {});

    if (widget.original == null && widget.draft == null && (widget.initialBody ?? '').isEmpty) {
      final saved = await DraftAutosave.load();
      if (saved == null || !mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Найден несохранённый черновик'),
          content: Text('Кому: ${saved['to'] ?? ''}\nТема: ${saved['subject'] ?? ''}'),
          actions: [
            TextButton(
              onPressed: () {
                DraftAutosave.clear();
                Navigator.pop(ctx, false);
              },
              child: const Text('Удалить'),
            ),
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
    }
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

  dynamic _svc() => ref.read(hubProvider).byId(_from?.id) ?? ref.read(mailServiceProvider);

  void _switchFrom(NexusMailAccount a) {
    final old = _from;
    if (old != null && old.signature.trim().isNotEmpty) {
      _body.text = _body.text.replaceAll(old.signature.trim(), a.signature.trim());
    } else if (a.signature.trim().isNotEmpty) {
      _body.text = '${_body.text}\n\n-- \n${a.signature.trim()}';
    }
    setState(() => _from = a);
  }

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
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
        'to': _to.text,
        'cc': _cc.text,
        'bcc': _bcc.text,
        'subject': _subject.text,
        'body': _body.text,
      });
    });
  }

  String get _fullBody {
    final q = widget.quotedText ?? '';
    return q.isEmpty ? _body.text : '${_body.text}\n\n$q';
  }

  String get _recipients {
    var t = _to.text.trim();
    if (t.isEmpty && widget.original != null && !widget.isForward) {
      t = senderOf(widget.original!)?.email ?? '';
    }
    return t;
  }

  Future<void> _pick() async {
    final picked = await openFiles();
    if (picked.isEmpty) return;
    final add = <OutgoingAttachment>[];
    for (final x in picked) {
      add.add(OutgoingAttachment(path: x.path, name: x.name, size: await x.length()));
    }
    final danger = add
        .where((f) => RegExp(r'\.(exe|scr|bat|cmd|js|vbs|com|pif|jar)$', caseSensitive: false).hasMatch(f.name))
        .toList();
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
    if (total > 20 * 1024 * 1024) {
      _toast('Вложения больше 20 МБ — письмо может не дойти');
    }
    if (mounted) setState(() => _files.addAll(add));
  }

  Future<void> _pickContacts(TextEditingController target) async {
    final picked = await Navigator.push<List<Contact>>(
        context, MaterialPageRoute(builder: (_) => const ContactPickerScreen()));
    if (picked == null || picked.isEmpty) return;
    final existing = target.text.trim();
    final add = picked.map((c) => c.email).join(', ');
    setState(() => target.text = existing.isEmpty ? add : '$existing, $add');
    _scheduleAutosave();
  }

  Future<void> _pickTemplate() async {
    final list = ref.read(templatesProvider);
    if (list.isEmpty) {
      _toast('Шаблонов нет — добавьте их в настройках');
      return;
    }
    final t = await showModalBottomSheet<QuickTemplate>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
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
        ]),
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
    _scheduleAutosave();
  }

  Future<void> _queue({DateTime? when}) async {
    final acc = _from ?? ref.read(currentAccountProvider);
    if (acc == null) {
      _toast('Нет активного аккаунта');
      return;
    }
    if (_recipients.isEmpty) {
      _toast('Укажите получателя');
      return;
    }
    await ref.read(outboxProvider.notifier).add(
          accountId: acc.id,
          from: MailAddress(acc.name, acc.email),
          to: _recipients,
          cc: _cc.text,
          bcc: _bcc.text,
          subject: _subject.text,
          body: _fullBody,
          attachments: _files,
          inReplyTo: widget.original?.envelope?.messageId,
          sendAfter: when,
        );
    await DraftAutosave.clear();
    if (!mounted) return;
    _toast(when == null
        ? 'Нет сети — письмо в «Исходящих»'
        : 'Запланировано на ${MailDates.full(when)}');
    Navigator.pop(context);
  }

  Future<void> _sendLater() async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context,
        initialDate: now.add(const Duration(days: 1)),
        firstDate: now,
        lastDate: now.add(const Duration(days: 365)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 9, minute: 0));
    if (!mounted) return;
    await _queue(when: DateTime(d.year, d.month, d.day, t?.hour ?? 9, t?.minute ?? 0));
  }

  Future<void> _saveDraft() async {
    final service = _svc();
    if (!service.isConnected) {
      _toast('Нет соединения — черновик сохранён локально');
      await DraftAutosave.save({
        'to': _to.text, 'cc': _cc.text, 'bcc': _bcc.text,
        'subject': _subject.text, 'body': _body.text,
      });
      if (mounted) Navigator.pop(context);
      return;
    }
    setState(() => _sending = true);
    try {
      await _svc().saveComposedDraft(
        to: _to.text,
        cc: _cc.text,
        bcc: _bcc.text,
        subject: _subject.text,
        body: _fullBody,
        attachments: _files,
      );
      await DraftAutosave.clear();
      if (mounted) {
        _toast('Черновик сохранён');
        Navigator.pop(context);
      }
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _send() async {
    if (_recipients.isEmpty) {
      _toast('Укажите получателя');
      return;
    }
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
      if (go != true) {
        if (mounted) await _pick();
        return;
      }
      if (!mounted) return;
    }

    final service = ref.read(mailServiceProvider);
    if (!service.isConnected) {
      await _queue();
      return;
    }

    setState(() => _sending = true);
    try {
      final delay = ref.read(settingsProvider).sendDelaySeconds;
      if (delay > 0) {
        final acc0 = _from ?? ref.read(currentAccountProvider);
        if (acc0 == null) { _toast('Нет активного аккаунта'); return; }
        await ref.read(outboxProvider.notifier).add(
              accountId: acc0.id,
              from: MailAddress(acc0.name, acc0.email),
              to: _recipients,
              cc: _cc.text,
              bcc: _bcc.text,
              subject: _subject.text,
              body: _fullBody,
              attachments: _files,
              inReplyTo: widget.original?.envelope?.messageId,
              sendAfter: DateTime.now().add(Duration(seconds: delay)),
            );
        await DraftAutosave.clear();
        if (!mounted) return;
        final messenger = ScaffoldMessenger.of(context);
        Navigator.pop(context);
        messenger.showSnackBar(SnackBar(
          duration: Duration(seconds: delay),
          content: Text('Отправка через $delay с…'),
          action: SnackBarAction(
            label: 'ОТМЕНИТЬ',
            onPressed: () {
              final list = ref.read(outboxProvider);
              if (list.isNotEmpty) {
                ref.read(outboxProvider.notifier).remove(list.last.id);
                messenger.showSnackBar(const SnackBar(content: Text('Отправка отменена, письмо в исходящих')));
              }
            },
          ),
        ));
        return;
      }
      final acc = _from ?? ref.read(currentAccountProvider);
      await _svc().sendComposed(
        to: _recipients,
        cc: _cc.text,
        bcc: _bcc.text,
        subject: _subject.text,
        body: _fullBody,
        attachments: _files,
        inReplyTo: widget.original?.envelope?.messageId,
        signatureImagePath: acc?.signatureImage ?? '',
      );
      if (widget.draft != null) {
        try {
          await ref.read(hubProvider).removeBulk([widget.draft!], folderPath: widget.folderPath);
        } catch (_) {}
      }
      await DraftAutosave.clear();
      if (mounted) {
        _toast('Письмо отправлено');
        Navigator.pop(context);
      }
    } catch (e) {
      _toast('Ошибка отправки: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _confirmExit() async {
    final dirty = _body.text.trim().isNotEmpty ||
        _to.text.trim().isNotEmpty ||
        _subject.text.trim().isNotEmpty;
    if (!dirty) {
      Navigator.pop(context);
      return;
    }
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Черновик не отправлен'),
        content: const Text('Сохранить письмо в черновики перед выходом?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('Отмена')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'drop'), child: const Text('Отбросить')),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Сохранить')),
        ],
      ),
    );
    if (!mounted) return;
    if (v == 'save') {
      await _saveDraft();
      return;
    }
    if (v == 'drop') {
      await DraftAutosave.clear();
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _sending;
    final title = widget.isForward
        ? 'Пересылка'
        : (widget.original != null ? 'Ответ' : (widget.draft != null ? 'Черновик' : 'Новое письмо'));

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.enter): () {
          if (!busy) _send();
        },
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.shift, LogicalKeyboardKey.enter): () {
          if (!busy) _sendLater();
        },
        LogicalKeySet(LogicalKeyboardKey.control, LogicalKeyboardKey.keyS): () {
          if (!busy) _saveDraft();
        },
      },
      child: Focus(
        autofocus: false,
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, result) async {
            if (didPop) return;
            await _confirmExit();
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(title),
              actions: [
                IconButton(
                  tooltip: 'Шаблоны',
                  icon: const Icon(Icons.bolt_outlined),
                  onPressed: busy ? null : _pickTemplate,
                ),
                IconButton(
                  tooltip: 'Отправить позже (Ctrl+Shift+Enter)',
                  icon: const Icon(Icons.schedule_send_outlined),
                  onPressed: busy ? null : _sendLater,
                ),
                IconButton(
                  tooltip: 'Прикрепить файлы',
                  icon: const Icon(Icons.attach_file),
                  onPressed: busy ? null : _pick,
                ),
                IconButton(
                  tooltip: 'Сохранить черновик (Ctrl+S)',
                  icon: const Icon(Icons.save_outlined),
                  onPressed: busy ? null : _saveDraft,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  child: FilledButton.icon(
                    onPressed: busy ? null : _send,
                    icon: busy
                        ? const SizedBox(
                            width: 14, height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.send, size: 16),
                    label: const Text('Отправить'),
                  ),
                ),
              ],
            ),
            body: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Builder(builder: (ctx) {
                    final accs = ref.watch(accountsProvider).where((a) => !a.needsPassword).toList();
                    if (accs.length < 2) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: DropdownButtonFormField<String>(
                        initialValue: accs.any((a) => a.id == _from?.id) ? _from?.id : null,
                        decoration: const InputDecoration(labelText: 'От кого', border: OutlineInputBorder()),
                        items: accs
                            .map((a) => DropdownMenuItem(value: a.id, child: Text('${a.name} · ${a.email}', overflow: TextOverflow.ellipsis)))
                            .toList(),
                        onChanged: (id) {
                          if (id == null) return;
                          _switchFrom(accs.firstWhere((a) => a.id == id));
                        },
                      ),
                    );
                  }),
                  RecipientField(
                    controller: _to,
                    label: 'Кому',
                    onBook: () => _pickContacts(_to),
                    onChanged: (_) => _scheduleAutosave(),
                  ),
                  const SizedBox(height: 10),
                  RecipientField(
                    controller: _cc,
                    label: 'Копия (CC)',
                    onBook: () => _pickContacts(_cc),
                    onChanged: (_) => _scheduleAutosave(),
                  ),
                  const SizedBox(height: 10),
                  RecipientField(
                    controller: _bcc,
                    label: 'Скрытая копия (BCC)',
                    onBook: () => _pickContacts(_bcc),
                    onChanged: (_) => _scheduleAutosave(),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _subject,
                    onChanged: (_) => _scheduleAutosave(),
                    decoration: const InputDecoration(labelText: 'Тема', border: OutlineInputBorder()),
                  ),
                  if (widget.original != null && !widget.isForward)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('Ответить всем получателям', style: TextStyle(fontSize: 13)),
                      value: _replyAll,
                      onChanged: (v) {
                        setState(() => _replyAll = v);
                        _bootstrap();
                      },
                    ),
                  if (_files.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Вложения: ${_files.length}',
                          style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 44,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: _files
                            .map((f) => Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: InputChip(
                                    avatar: const Icon(Icons.insert_drive_file, size: 16),
                                    label: Text('${f.name} · ${_sz(f.size)}'),
                                    onDeleted: () => setState(() => _files.remove(f)),
                                  ),
                                ))
                            .toList(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _body,
                    onChanged: (_) => _scheduleAutosave(),
                    maxLines: null,
                    minLines: 12,
                    keyboardType: TextInputType.multiline,
                    decoration: const InputDecoration(
                      labelText: 'Текст письма',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Ctrl+Enter — отправить · Ctrl+S — черновик · Ctrl+Shift+Enter — отправить позже',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
