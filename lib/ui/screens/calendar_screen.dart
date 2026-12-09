import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/calendar_event.dart';
import '../../providers/calendar_providers.dart';
import '../../services/calendar_store.dart';
import '../../services/mail_dates.dart';
import '../components/calendar_views.dart';
import '../tb_theme.dart';
import 'event_edit_screen.dart';
import 'caldav_screen.dart';
import '../../providers/caldav_providers.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});
  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  bool _busy = false;

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _create(DateTime at) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => EventEditScreen(initialStart: at)));
  }

  Future<void> _openEvent(CalEvent e) async {
    final books = ref.read(calBookByIdProvider);
    final color = books[e.bookId]?.tint ?? Tb.accent(context);
    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Tb.surface(context),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              const SizedBox(width: 10),
              Expanded(child: Text(e.title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 10),
            Text(e.allDay
                ? 'Весь день · ${MailDates.short(e.start)}'
                : '${MailDates.full(e.start)} — ${MailDates.full(e.end)}'),
            if (e.location.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text('Место: ${e.location}')),
            if (e.organizer.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text('Организатор: ${e.organizer}')),
            if (e.attendees.isNotEmpty)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text('Участники: ${e.attendees.join(', ')}')),
            if (e.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: SelectableText(e.description, style: const TextStyle(fontSize: 13)),
              ),
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.icon(
                onPressed: () => Navigator.pop(ctx, 'edit'),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Изменить'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'dup'),
                icon: const Icon(Icons.copy_all_outlined, size: 16),
                label: const Text('Дублировать'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'ics'),
                icon: const Icon(Icons.ios_share, size: 16),
                label: const Text('Экспорт .ics'),
              ),
              OutlinedButton.icon(
                onPressed: () => Navigator.pop(ctx, 'del'),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Удалить'),
              ),
            ]),
          ]),
        ),
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'edit') {
      await Navigator.push(context, MaterialPageRoute(builder: (_) => EventEditScreen(event: e)));
    }
    if (action == 'dup') {
      final copy = CalEvent(
        id: 'ev_${DateTime.now().microsecondsSinceEpoch}',
        bookId: e.bookId,
        title: '${e.title} (копия)',
        start: e.start.add(const Duration(days: 1)),
        end: e.end.add(const Duration(days: 1)),
        allDay: e.allDay,
        location: e.location,
        description: e.description,
        reminderMinutes: e.reminderMinutes,
        repeat: e.repeat,
        updatedAt: DateTime.now(),
      );
      await ref.read(calEventsProvider.notifier).upsert(copy);
      _toast('Событие продублировано на следующий день');
    }
    if (action == 'ics') {
      final body = CalendarStore.exportIcs([e], name: e.title);
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}${Platform.pathSeparator}event.ics');
      await f.writeAsString(body, flush: true);
      await Share.shareXFiles([XFile(f.path)], text: e.title);
    }
    if (action == 'del') {
      final removed = ref.read(calEventsProvider).firstWhere(
            (x) => x.id == e.id.split('@').first,
            orElse: () => e,
          );
      await ref.read(calEventsProvider.notifier).remove(e.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Удалено: ${e.title}'),
        action: SnackBarAction(
          label: 'ОТМЕНИТЬ',
          onPressed: () => ref.read(calEventsProvider.notifier).upsert(removed),
        ),
      ));
    }
  }

  Future<void> _import() async {
    final x = await openFile(acceptedTypeGroups: [
      const XTypeGroup(label: 'Календари', extensions: ['ics', 'ical', 'ifb']),
    ]);
    if (x == null) return;
    setState(() => _busy = true);
    try {
      final events = CalendarStore.importIcs(await x.readAsString(), 'mail');
      var n = 0;
      for (final e in events) {
        await ref.read(calEventsProvider.notifier).upsert(e);
        n++;
      }
      _toast('Импортировано событий: $n');
    } catch (e) {
      _toast('Ошибка импорта: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _export() async {
    final events = ref.read(calVisibleProvider);
    if (events.isEmpty) {
      _toast('Нечего экспортировать');
      return;
    }
    final body = CalendarStore.exportIcs(events);
    final name = 'nexusmail-calendar-${DateTime.now().toIso8601String().substring(0, 10)}.ics';
    if (Platform.isAndroid || Platform.isIOS) {
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}${Platform.pathSeparator}$name');
      await f.writeAsString(body, flush: true);
      await Share.shareXFiles([XFile(f.path)], text: 'Календарь NexusMail');
    } else {
      final loc = await getSaveLocation(suggestedName: name);
      if (loc == null) return;
      await File(loc.path).writeAsString(body, flush: true);
      _toast('Сохранено: ${loc.path}');
    }
  }

  Future<void> _newBook() async {
    final ctrl = TextEditingController();
    var color = calendarPalette[ref.read(calBooksProvider).length % calendarPalette.length];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Новый календарь'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'Название')),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: calendarPalette
                  .map((c) => InkWell(
                        onTap: () => set(() => color = c),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: Border.all(color: color == c ? Colors.white : Colors.transparent, width: 2),
                          ),
                        ),
                      ))
                  .toList(),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Создать')),
          ],
        ),
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    await ref.read(calBooksProvider.notifier).upsert(CalBook(
          id: 'book_${DateTime.now().microsecondsSinceEpoch}',
          name: ctrl.text.trim(),
          color: color.toARGB32(),
        ));
    _toast('Календарь создан');
  }

  void _shift(int dir) {
    final view = ref.read(calViewProvider);
    final a = ref.read(calAnchorProvider);
    DateTime next;
    switch (view) {
      case CalView.month:
        next = DateTime(a.year, a.month + dir, 1);
        break;
      case CalView.week:
        next = a.add(Duration(days: 7 * dir));
        break;
      case CalView.day:
        next = a.add(Duration(days: dir));
        break;
      case CalView.agenda:
        next = a.add(Duration(days: 30 * dir));
        break;
    }
    ref.read(calAnchorProvider.notifier).state = next;
    ref.read(calSelectedProvider.notifier).state = next;
  }

  Widget _controls(BuildContext context) {
    final books = ref.watch(calBooksProvider);
    final events = ref.watch(calEventsProvider);
    final view = ref.watch(calViewProvider);
    final anchor = ref.watch(calAnchorProvider);
    final weekStart = ref.watch(calWeekStartProvider);
    final hourH = ref.watch(calHourHeightProvider);
    final workStart = ref.watch(calWorkStartProvider);
    final workEnd = ref.watch(calWorkEndProvider);
    final weekends = ref.watch(calShowWeekendsProvider);
    final declined = ref.watch(calShowDeclinedProvider);
    final reminder = ref.watch(calDefaultReminderProvider);
    final sync = ref.watch(calSyncStateProvider);

    Widget label(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
          child: Text(t.toUpperCase(),
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: .7, color: Tb.muted(context))),
        );

    return Container(
      width: 268,
      color: Tb.pane(context),
      child: Scrollbar(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 20),
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: FilledButton.icon(
                onPressed: () => _create(DateTime(anchor.year, anchor.month, anchor.day, 10)),
                icon: const Icon(Icons.add, size: 16),
                label: const Text('Новое событие'),
              ),
            ),
            label('Вид'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final v in CalView.values)
                  ChoiceChip(
                    label: Text(const ['Месяц', 'Неделя', 'День', 'Список'][CalView.values.indexOf(v)]),
                    selected: view == v,
                    onSelected: (_) => ref.read(calViewProvider.notifier).state = v,
                  ),
              ]),
            ),
            label('Мини-месяц'),
            _MiniMonth(anchor: anchor, weekStart: weekStart),
            label('Календари'),
            ...books.map((b) {
              final count = events.where((e) => e.id.isNotEmpty && e.bookId == b.id).length;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(children: [
                  Checkbox(
                    value: b.visible,
                    activeColor: b.tint,
                    onChanged: (v) => ref.read(calBooksProvider.notifier).upsert(b.copyWith(visible: v ?? true)),
                  ),
                  Expanded(child: Text(b.name, style: const TextStyle(fontSize: 12.5), overflow: TextOverflow.ellipsis)),
                  Text('$count', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_horiz, size: 16),
                    onSelected: (v) async {
                      if (v == 'del') {
                        await ref.read(calBooksProvider.notifier).remove(b.id);
                        _toast('Календарь скрыт из списка');
                      }
                      if (v.startsWith('c')) {
                        final idx = int.parse(v.substring(1));
                        await ref.read(calBooksProvider.notifier).upsert(b.copyWith(color: calendarPalette[idx].toARGB32()));
                      }
                    },
                    itemBuilder: (ctx) => [
                      for (var i = 0; i < calendarPalette.length; i++)
                        PopupMenuItem(
                          value: 'c$i',
                          child: Row(children: [
                            Container(width: 12, height: 12, decoration: BoxDecoration(color: calendarPalette[i], shape: BoxShape.circle)),
                            const SizedBox(width: 8),
                            Text('Цвет ${i + 1}'),
                          ]),
                        ),
                      const PopupMenuDivider(),
                      const PopupMenuItem(value: 'del', child: Text('Удалить календарь')),
                    ],
                  ),
                ]),
              );
            }),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: OutlinedButton.icon(
                onPressed: _newBook,
                icon: const Icon(Icons.add, size: 15),
                label: const Text('Календарь'),
              ),
            ),
            label('Сетка времени'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Высота часа: ${hourH.round()} px', style: const TextStyle(fontSize: 11.5)),
                Slider(
                  value: hourH,
                  min: 30,
                  max: 96,
                  divisions: 22,
                  label: '${hourH.round()}',
                  onChanged: (v) => ref.read(calHourHeightProvider.notifier).state = v,
                ),
                Text('Рабочий день: ${workStart.round()}:00 — ${workEnd.round()}:00',
                    style: const TextStyle(fontSize: 11.5)),
                RangeSlider(
                  values: RangeValues(workStart, workEnd),
                  min: 0,
                  max: 24,
                  divisions: 24,
                  labels: RangeLabels('${workStart.round()}:00', '${workEnd.round()}:00'),
                  onChanged: (v) {
                    ref.read(calWorkStartProvider.notifier).state = v.start;
                    ref.read(calWorkEndProvider.notifier).state = v.end;
                  },
                ),
              ]),
            ),
            label('Параметры'),
            SwitchListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              title: const Text('Выходные', style: TextStyle(fontSize: 12.5)),
              value: weekends,
              onChanged: (v) => ref.read(calShowWeekendsProvider.notifier).state = v,
            ),
            SwitchListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
              title: const Text('Отменённые события', style: TextStyle(fontSize: 12.5)),
              value: declined,
              onChanged: (v) => ref.read(calShowDeclinedProvider.notifier).state = v,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: DropdownButtonFormField<int>(
                initialValue: weekStart,
                decoration: const InputDecoration(labelText: 'Начало недели'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('Понедельник')),
                  DropdownMenuItem(value: 7, child: Text('Воскресенье')),
                ],
                onChanged: (v) => ref.read(calWeekStartProvider.notifier).state = v ?? 1,
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: DropdownButtonFormField<int>(
                initialValue: reminder,
                decoration: const InputDecoration(labelText: 'Напоминание по умолчанию'),
                items: const [
                  DropdownMenuItem(value: -1, child: Text('Без напоминания')),
                  DropdownMenuItem(value: 5, child: Text('За 5 минут')),
                  DropdownMenuItem(value: 10, child: Text('За 10 минут')),
                  DropdownMenuItem(value: 30, child: Text('За 30 минут')),
                  DropdownMenuItem(value: 60, child: Text('За час')),
                ],
                onChanged: (v) => ref.read(calDefaultReminderProvider.notifier).state = v ?? 10,
              ),
            ),
            label('Данные'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _import,
                  icon: const Icon(Icons.file_download_outlined, size: 15),
                  label: const Text('Импорт'),
                ),
                OutlinedButton.icon(
                  onPressed: _export,
                  icon: const Icon(Icons.file_upload_outlined, size: 15),
                  label: const Text('Экспорт'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    setState(() => _busy = true);
                    final n = await CalendarCloud.pull(ref);
                    await CalendarCloud.push(ref);
                    if (mounted) setState(() => _busy = false);
                    _toast('Синхронизация завершена, обновлено: $n');
                  },
                  icon: const Icon(Icons.sync, size: 15),
                  label: const Text('Облако'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CalDavScreen())),
                  icon: const Icon(Icons.cloud_sync_outlined, size: 15),
                  label: const Text('Из почты'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final n = await CalDavSync.harvestMail(ref);
                    _toast('Из писем добавлено: $n');
                  },
                  icon: const Icon(Icons.move_to_inbox_outlined, size: 15),
                  label: const Text('Приглашения'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    ref.read(calHourHeightProvider.notifier).state = 52;
                    ref.read(calWorkStartProvider.notifier).state = 8;
                    ref.read(calWorkEndProvider.notifier).state = 20;
                    ref.read(calShowWeekendsProvider.notifier).state = true;
                    ref.read(calShowDeclinedProvider.notifier).state = true;
                    ref.read(calWeekStartProvider.notifier).state = 1;
                    ref.read(calSearchProvider.notifier).state = '';
                    _toast('Параметры вида сброшены');
                  },
                  icon: const Icon(Icons.restart_alt, size: 15),
                  label: const Text('Сброс'),
                ),
              ]),
            ),
            if (sync.isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(sync, style: TextStyle(fontSize: 11, color: Tb.accent(context))),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final view = ref.watch(calViewProvider);
    final anchor = ref.watch(calAnchorProvider);
    final events = ref.watch(calVisibleProvider);
    final wide = MediaQuery.of(context).size.width >= 1000;
    final title = view == CalView.month
        ? '${calMonthNames[anchor.month - 1]} ${anchor.year}'
        : (view == CalView.day ? MailDates.full(anchor).substring(0, 8) : 'Неделя ${MailDates.short(anchor)}');

    final body = switch (view) {
      CalView.month => CalMonthView(
          onPickDay: (d) {
            ref.read(calSelectedProvider.notifier).state = d;
            ref.read(calAnchorProvider.notifier).state = d;
          },
          onOpen: _openEvent),
      CalView.week => CalTimeGrid(days: 7, onCreateAt: _create, onOpen: _openEvent),
      CalView.day => CalTimeGrid(days: 1, onCreateAt: _create, onOpen: _openEvent),
      CalView.agenda => CalAgendaView(onOpen: _openEvent),
    };

    final toolbar = Container(
      color: Tb.pane(context),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(children: [
        IconButton(iconSize: 18, icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
        IconButton(iconSize: 18, icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
        OutlinedButton(
          onPressed: () {
            final now = DateTime.now();
            ref.read(calAnchorProvider.notifier).state = now;
            ref.read(calSelectedProvider.notifier).state = now;
          },
          child: const Text('Сегодня'),
        ),
        const SizedBox(width: 12),
        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            onChanged: (v) => ref.read(calSearchProvider.notifier).state = v,
            decoration: const InputDecoration(
              hintText: 'Поиск событий…',
              prefixIcon: Icon(Icons.search, size: 16),
              prefixIconConstraints: BoxConstraints(minWidth: 30, minHeight: 24),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text('${events.length} соб.', style: TextStyle(fontSize: 11.5, color: Tb.muted(context))),
        if (!wide)
          Builder(
            builder: (ctx) => IconButton(
              tooltip: 'Параметры',
              icon: const Icon(Icons.tune),
              onPressed: () => Scaffold.of(ctx).openEndDrawer(),
            ),
          ),
      ]),
    );

    return Scaffold(
      backgroundColor: Tb.bg(context),
      appBar: AppBar(
        title: const Text('Календарь'),
        actions: [
          IconButton(
            tooltip: 'Новое событие',
            icon: const Icon(Icons.add),
            onPressed: () => _create(DateTime(anchor.year, anchor.month, anchor.day, 10)),
          ),
        ],
      ),
      endDrawer: wide ? null : Drawer(backgroundColor: Tb.pane(context), child: _controls(context)),
      body: Column(children: [
        toolbar,
        Divider(height: 1, color: Tb.border(context)),
        Expanded(
          child: wide
              ? Row(children: [
                  _controls(context),
                  VerticalDivider(width: 1, color: Tb.border(context)),
                  Expanded(child: body),
                ])
              : body,
        ),
      ]),
    );
  }
}

class _MiniMonth extends ConsumerWidget {
  final DateTime anchor;
  final int weekStart;
  const _MiniMonth({required this.anchor, required this.weekStart});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final first = DateTime(anchor.year, anchor.month, 1);
    final shift = (first.weekday - weekStart + 7) % 7;
    final start = first.subtract(Duration(days: shift));
    final today = calDayOnly(DateTime.now());
    final selected = calDayOnly(ref.watch(calSelectedProvider));
    final events = ref.watch(calEventsProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(children: [
        Row(
          children: List.generate(7, (i) {
            final wd = ((weekStart - 1 + i) % 7);
            return Expanded(
              child: Text(calWeekNames[wd],
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 9.5, color: Tb.muted(context))),
            );
          }),
        ),
        const SizedBox(height: 4),
        ...List.generate(6, (r) {
          return Row(
            children: List.generate(7, (c) {
              final d = start.add(Duration(days: r * 7 + c));
              final has = events.any((e) => calDayOnly(e.start) == d);
              final isSel = d == selected;
              return Expanded(
                child: InkWell(
                  onTap: () {
                    ref.read(calAnchorProvider.notifier).state = d;
                    ref.read(calSelectedProvider.notifier).state = d;
                  },
                  child: Container(
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSel ? Tb.accent(context).withValues(alpha: .22) : Colors.transparent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text('${d.day}',
                          style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: d == today ? FontWeight.w800 : FontWeight.normal,
                              color: d.month == anchor.month ? Tb.text(context) : Tb.muted(context))),
                      Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: has ? Tb.accent(context) : Colors.transparent,
                        ),
                      ),
                    ]),
                  ),
                ),
              );
            }),
          );
        }),
      ]),
    );
  }
}
