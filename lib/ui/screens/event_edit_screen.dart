import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/calendar_event.dart';
import '../../providers/calendar_providers.dart';
import '../../services/mail_dates.dart';
import '../tb_theme.dart';

class EventEditScreen extends ConsumerStatefulWidget {
  final CalEvent? event;
  final DateTime? initialStart;
  const EventEditScreen({super.key, this.event, this.initialStart});
  @override
  ConsumerState<EventEditScreen> createState() => _EventEditScreenState();
}

class _EventEditScreenState extends ConsumerState<EventEditScreen> {
  final _title = TextEditingController();
  final _location = TextEditingController();
  final _desc = TextEditingController();
  final _attendees = TextEditingController();
  late DateTime _start;
  late DateTime _end;
  late bool _allDay;
  late String _bookId;
  late int _reminder;
  late CalRepeat _repeat;
  late String _status;

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    final books = ref.read(calBooksProvider);
    _title.text = e?.title ?? '';
    _location.text = e?.location ?? '';
    _desc.text = e?.description ?? '';
    _attendees.text = e?.attendees.join(', ') ?? '';
    _start = e?.start ?? widget.initialStart ?? DateTime.now();
    _end = e?.end ?? _start.add(const Duration(hours: 1));
    _allDay = e?.allDay ?? false;
    _bookId = e?.bookId ?? (books.isNotEmpty ? books.first.id : 'personal');
    _reminder = e?.reminderMinutes ?? ref.read(calDefaultReminderProvider);
    _repeat = e?.repeat ?? CalRepeat.none;
    _status = e?.status ?? 'confirmed';
  }

  @override
  void dispose() {
    _title.dispose();
    _location.dispose();
    _desc.dispose();
    _attendees.dispose();
    super.dispose();
  }

  Future<void> _pickDate(bool isStart) async {
    final base = isStart ? _start : _end;
    final d = await showDatePicker(
        context: context, initialDate: base, firstDate: DateTime(2000), lastDate: DateTime(2100));
    if (d == null || !mounted) return;
    setState(() {
      if (isStart) {
        final delta = _end.difference(_start);
        _start = DateTime(d.year, d.month, d.day, _start.hour, _start.minute);
        _end = _start.add(delta);
      } else {
        _end = DateTime(d.year, d.month, d.day, _end.hour, _end.minute);
      }
    });
  }

  Future<void> _pickTime(bool isStart) async {
    final base = isStart ? _start : _end;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
    if (t == null || !mounted) return;
    setState(() {
      if (isStart) {
        final delta = _end.difference(_start);
        _start = DateTime(_start.year, _start.month, _start.day, t.hour, t.minute);
        _end = _start.add(delta);
      } else {
        _end = DateTime(_end.year, _end.month, _end.day, t.hour, t.minute);
      }
    });
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Введите название события')));
      return;
    }
    if (!_end.isAfter(_start)) _end = _start.add(const Duration(minutes: 30));
    final e = CalEvent(
      id: widget.event?.id.split('@').first ?? 'ev_${DateTime.now().microsecondsSinceEpoch}',
      bookId: _bookId,
      title: _title.text.trim(),
      start: _allDay ? DateTime(_start.year, _start.month, _start.day) : _start,
      end: _allDay ? DateTime(_end.year, _end.month, _end.day).add(const Duration(days: 1)) : _end,
      allDay: _allDay,
      location: _location.text.trim(),
      description: _desc.text.trim(),
      organizer: widget.event?.organizer ?? '',
      attendees: _attendees.text.split(RegExp(r'[,;]')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList(),
      status: _status,
      reminderMinutes: _reminder,
      repeat: _repeat,
      updatedAt: DateTime.now(),
    );
    await ref.read(calEventsProvider.notifier).upsert(e);
    await CalendarCloud.push(ref);
    if (mounted) Navigator.pop(context, e);
  }

  InputDecoration _d(String l) => InputDecoration(labelText: l, border: const OutlineInputBorder());

  @override
  Widget build(BuildContext context) {
    final books = ref.watch(calBooksProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.event == null ? 'Новое событие' : 'Событие'),
        actions: [
          IconButton(tooltip: 'Сохранить', icon: const Icon(Icons.check), onPressed: _save),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(controller: _title, decoration: _d('Название'), autofocus: true),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: books.any((b) => b.id == _bookId) ? _bookId : null,
            decoration: _d('Календарь'),
            items: books
                .map((b) => DropdownMenuItem(
                      value: b.id,
                      child: Row(children: [
                        Container(width: 10, height: 10, decoration: BoxDecoration(color: b.tint, shape: BoxShape.circle)),
                        const SizedBox(width: 8),
                        Text(b.name),
                      ]),
                    ))
                .toList(),
            onChanged: (v) => setState(() => _bookId = v ?? _bookId),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Весь день'),
            value: _allDay,
            onChanged: (v) => setState(() => _allDay = v),
          ),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: () => _pickDate(true),
              icon: const Icon(Icons.event, size: 16),
              label: Text(MailDates.short(_start)),
            )),
            const SizedBox(width: 8),
            if (!_allDay)
              Expanded(child: OutlinedButton.icon(
                onPressed: () => _pickTime(true),
                icon: const Icon(Icons.schedule, size: 16),
                label: Text('${_start.hour.toString().padLeft(2, '0')}:${_start.minute.toString().padLeft(2, '0')}'),
              )),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: () => _pickDate(false),
              icon: const Icon(Icons.event_available, size: 16),
              label: Text(MailDates.short(_allDay ? _end.subtract(const Duration(days: 1)) : _end)),
            )),
            const SizedBox(width: 8),
            if (!_allDay)
              Expanded(child: OutlinedButton.icon(
                onPressed: () => _pickTime(false),
                icon: const Icon(Icons.schedule, size: 16),
                label: Text('${_end.hour.toString().padLeft(2, '0')}:${_end.minute.toString().padLeft(2, '0')}'),
              )),
          ]),
          const SizedBox(height: 12),
          TextField(controller: _location, decoration: _d('Место')),
          const SizedBox(height: 12),
          TextField(controller: _attendees, decoration: _d('Участники (через запятую)')),
          const SizedBox(height: 12),
          TextField(controller: _desc, maxLines: 5, decoration: _d('Описание')),
          const SizedBox(height: 12),
          DropdownButtonFormField<CalRepeat>(
            initialValue: _repeat,
            decoration: _d('Повтор'),
            items: const [
              DropdownMenuItem(value: CalRepeat.none, child: Text('Не повторяется')),
              DropdownMenuItem(value: CalRepeat.daily, child: Text('Каждый день')),
              DropdownMenuItem(value: CalRepeat.weekly, child: Text('Каждую неделю')),
              DropdownMenuItem(value: CalRepeat.monthly, child: Text('Каждый месяц')),
              DropdownMenuItem(value: CalRepeat.yearly, child: Text('Каждый год')),
            ],
            onChanged: (v) => setState(() => _repeat = v ?? CalRepeat.none),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: _reminder,
            decoration: _d('Напоминание'),
            items: const [
              DropdownMenuItem(value: -1, child: Text('Без напоминания')),
              DropdownMenuItem(value: 0, child: Text('В момент начала')),
              DropdownMenuItem(value: 5, child: Text('За 5 минут')),
              DropdownMenuItem(value: 10, child: Text('За 10 минут')),
              DropdownMenuItem(value: 30, child: Text('За 30 минут')),
              DropdownMenuItem(value: 60, child: Text('За час')),
              DropdownMenuItem(value: 1440, child: Text('За сутки')),
            ],
            onChanged: (v) => setState(() => _reminder = v ?? -1),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _status,
            decoration: _d('Статус'),
            items: const [
              DropdownMenuItem(value: 'confirmed', child: Text('Подтверждено')),
              DropdownMenuItem(value: 'tentative', child: Text('Под вопросом')),
              DropdownMenuItem(value: 'cancelled', child: Text('Отменено')),
            ],
            onChanged: (v) => setState(() => _status = v ?? 'confirmed'),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save_outlined), label: const Text('Сохранить событие')),
          const SizedBox(height: 8),
          Text('События синхронизируются с облаком, если включена автосинхронизация.',
              style: TextStyle(fontSize: 12, color: Tb.muted(context))),
        ],
      ),
    );
  }
}
