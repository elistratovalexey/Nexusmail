import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/contact.dart';
import '../../providers/contacts_providers.dart';
import '../../providers/calendar_providers.dart';
import '../../models/calendar_event.dart';
import '../../services/file_opener.dart';
import '../../services/mail_dates.dart';
import '../../services/message_store.dart';
import '../../services/smart_extract.dart';
import '../screens/compose_screen.dart';
import '../tb_theme.dart';

class SmartCards extends ConsumerStatefulWidget {
  final StoredMessage stored;
  const SmartCards({super.key, required this.stored});
  @override
  ConsumerState<SmartCards> createState() => _SmartCardsState();
}

class _SmartCardsState extends ConsumerState<SmartCards> {
  String? _code;
  IcsEvent? _event;
  VCardInfo? _person;
  String _icsPath = '';

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    final s = widget.stored;
    final text = '${s.subject}\n${s.plain}';
    _code = SmartExtract.otp(text);
    _event = SmartExtract.ics(s.plain);
    _person = SmartExtract.vcard(s.plain);
    for (final a in s.attachments) {
      final lower = a.fileName.toLowerCase();
      if (!a.exists) continue;
      if (lower.endsWith('.ics') && _event == null) {
        try {
          final body = await File(a.path).readAsString();
          _event = SmartExtract.ics(body);
          _icsPath = a.path;
        } catch (_) {}
      }
      if ((lower.endsWith('.vcf') || lower.endsWith('.vcard')) && _person == null) {
        try {
          _person = SmartExtract.vcard(await File(a.path).readAsString());
        } catch (_) {}
      }
    }
    if (mounted) setState(() {});
  }

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  void _replyEvent(bool accept) {
    final e = _event;
    if (e == null) return;
    if (e.organizer.isEmpty) {
      _toast('В приглашении не указан организатор');
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ComposeScreen(
          initialTo: e.organizer,
          initialBody: accept
              ? 'Здравствуйте!\n\nПринимаю приглашение «${e.summary}».\n\nС уважением,'
              : 'Здравствуйте!\n\nК сожалению, не смогу участвовать в «${e.summary}».\n\nС уважением,',
        ),
      ),
    );
  }

  Widget _shell({required IconData icon, required String title, required List<Widget> children}) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Tb.pane(context),
        border: Border.all(color: Tb.accent(context).withValues(alpha: .45)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, size: 16, color: Tb.accent(context)),
          const SizedBox(width: 8),
          Text(title.toUpperCase(),
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: .6, color: Tb.muted(context))),
        ]),
        const SizedBox(height: 8),
        ...children,
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final code = _code;
    final e = _event;
    final v = _person;
    if (code == null && e == null && v == null) return const SizedBox.shrink();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (code != null)
        _shell(icon: Icons.password, title: 'Код подтверждения', children: [
          Row(children: [
            SelectableText(code,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, fontFamily: 'monospace', letterSpacing: 3)),
            const Spacer(),
            FilledButton.tonalIcon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                _toast('Код скопирован');
              },
              icon: const Icon(Icons.copy, size: 15),
              label: const Text('Скопировать'),
            ),
          ]),
        ]),
      if (e != null)
        _shell(icon: Icons.event_outlined, title: 'Приглашение', children: [
          Text(e.summary, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          if (e.start != null)
            Text('${MailDates.full(e.start!)}${e.end != null ? " — ${MailDates.full(e.end!)}" : ""}',
                style: TextStyle(fontSize: 12, color: Tb.muted(context))),
          if (e.location.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('Место: ${e.location}', style: TextStyle(fontSize: 12, color: Tb.muted(context))),
            ),
          if (e.organizer.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('Организатор: ${e.organizer}', style: TextStyle(fontSize: 12, color: Tb.muted(context))),
            ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(onPressed: () => _replyEvent(true), icon: const Icon(Icons.check, size: 15), label: const Text('Принять')),
            OutlinedButton.icon(onPressed: () => _replyEvent(false), icon: const Icon(Icons.close, size: 15), label: const Text('Отклонить')),
            OutlinedButton.icon(
              onPressed: () async {
                final ev = CalEvent(
                  id: 'ics_${DateTime.now().microsecondsSinceEpoch}',
                  bookId: 'mail',
                  title: e.summary,
                  start: e.start ?? DateTime.now(),
                  end: e.end ?? (e.start ?? DateTime.now()).add(const Duration(hours: 1)),
                  location: e.location,
                  organizer: e.organizer,
                  reminderMinutes: 10,
                  updatedAt: DateTime.now(),
                );
                await ref.read(calEventsProvider.notifier).upsert(ev);
                await CalendarCloud.push(ref);
                _toast('Событие добавлено в календарь');
              },
              icon: const Icon(Icons.event_available_outlined, size: 15),
              label: const Text('В календарь NexusMail'),
            ),
            if (_icsPath.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () async {
                  final err = await FileOpener.open(_icsPath);
                  if (err != null) _toast('Не удалось открыть: $err');
                },
                icon: const Icon(Icons.calendar_month_outlined, size: 15),
                label: const Text('В календарь'),
              ),
          ]),
        ]),
      if (v != null)
        _shell(icon: Icons.badge_outlined, title: 'Визитка', children: [
          if (v.name.isNotEmpty) Text(v.name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          if (v.org.isNotEmpty) Text(v.org, style: TextStyle(fontSize: 12, color: Tb.muted(context))),
          if (v.email.isNotEmpty) SelectableText(v.email, style: const TextStyle(fontSize: 12.5)),
          if (v.phone.isNotEmpty) SelectableText(v.phone, style: const TextStyle(fontSize: 12.5)),
          const SizedBox(height: 10),
          FilledButton.tonalIcon(
            onPressed: () async {
              if (v.email.isEmpty) { _toast('В визитке нет адреса почты'); return; }
              await ref.read(contactsProvider.notifier).upsert(Contact(
                    id: 'c_${DateTime.now().microsecondsSinceEpoch}',
                    name: v.name,
                    email: v.email,
                    phone: v.phone,
                    company: v.org,
                    source: 'mail',
                    updatedAt: DateTime.now(),
                  ));
              _toast('Контакт добавлен в адресную книгу');
            },
            icon: const Icon(Icons.person_add_alt, size: 15),
            label: const Text('В контакты'),
          ),
        ]),
    ]);
  }
}
