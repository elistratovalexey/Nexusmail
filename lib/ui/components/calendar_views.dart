import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/calendar_event.dart';
import '../../providers/calendar_providers.dart';
import '../../services/mail_dates.dart';
import '../tb_theme.dart';

const calWeekNames = ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс'];
const calMonthNames = [
  'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
  'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь'
];

String calTime(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

class CalMonthView extends ConsumerWidget {
  final void Function(DateTime) onPickDay;
  final void Function(CalEvent) onOpen;
  const CalMonthView({super.key, required this.onPickDay, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final anchor = ref.watch(calAnchorProvider);
    final selected = ref.watch(calSelectedProvider);
    final weekStart = ref.watch(calWeekStartProvider);
    final weekends = ref.watch(calShowWeekendsProvider);
    final events = ref.watch(calVisibleProvider);
    final books = ref.watch(calBookByIdProvider);
    final start = calRangeStart(anchor, CalView.month, weekStart);
    final cols = weekends ? 7 : 5;
    final today = calDayOnly(DateTime.now());

    final names = <String>[];
    for (var i = 0; i < 7; i++) {
      final wd = ((weekStart - 1 + i) % 7) + 1;
      if (!weekends && wd > 5) continue;
      names.add(calWeekNames[wd - 1]);
    }

    return Column(children: [
      Container(
        color: Tb.pane(context),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: names
              .map((n) => Expanded(
                    child: Text(n,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: .5,
                            color: Tb.muted(context))),
                  ))
              .toList(),
        ),
      ),
      Expanded(
        child: LayoutBuilder(builder: (ctx, c) {
          final cells = <DateTime>[];
          for (var i = 0; i < 42; i++) {
            final d = start.add(Duration(days: i));
            if (!weekends && d.weekday > 5) continue;
            cells.add(d);
          }
          final rows = (cells.length / cols).ceil();
          final h = c.maxHeight / rows;
          return GridView.builder(
            padding: EdgeInsets.zero,
            physics: const ClampingScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisExtent: h),
            itemCount: cells.length,
            itemBuilder: (ctx, i) {
              final d = cells[i];
              final inMonth = d.month == anchor.month;
              final isToday = d == today;
              final isSel = calDayOnly(selected) == d;
              final dayEvents = events
                  .where((e) =>
                      calDayOnly(e.start) == d ||
                      (e.allDay && !e.start.isAfter(d) && e.end.isAfter(d)))
                  .toList();
              return InkWell(
                onTap: () => onPickDay(d),
                onDoubleTap: () => onPickDay(d),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSel
                        ? Tb.accent(context).withValues(alpha: .10)
                        : (inMonth ? Tb.surface(context) : Tb.bg(context)),
                    border: Border(
                      right: BorderSide(color: Tb.border(context), width: .6),
                      bottom: BorderSide(color: Tb.border(context), width: .6),
                    ),
                  ),
                  padding: const EdgeInsets.fromLTRB(5, 4, 5, 3),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isToday ? Tb.accent(context) : Colors.transparent,
                        ),
                        child: Text('${d.day}',
                            style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                                color: isToday
                                    ? Colors.white
                                    : (inMonth ? Tb.text(context) : Tb.muted(context)))),
                      ),
                      const Spacer(),
                      if (dayEvents.length > 3)
                        Text('+${dayEvents.length - 3}',
                            style: TextStyle(fontSize: 10, color: Tb.muted(context))),
                    ]),
                    const SizedBox(height: 2),
                    ...dayEvents.take(3).map((e) {
                      final color = books[e.bookId]?.tint ?? Tb.accent(context);
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: InkWell(
                          onTap: () => onOpen(e),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: .18),
                              border: Border(left: BorderSide(color: color, width: 3)),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(
                              e.allDay ? e.title : '${calTime(e.start)} ${e.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 10.5, color: Tb.text(context)),
                            ),
                          ),
                        ),
                      );
                    }),
                  ]),
                ),
              );
            },
          );
        }),
      ),
    ]);
  }
}

class CalTimeGrid extends ConsumerWidget {
  final int days;
  final void Function(DateTime) onCreateAt;
  final void Function(CalEvent) onOpen;
  const CalTimeGrid({super.key, required this.days, required this.onCreateAt, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final anchor = ref.watch(calAnchorProvider);
    final weekStart = ref.watch(calWeekStartProvider);
    final hourH = ref.watch(calHourHeightProvider);
    final workStart = ref.watch(calWorkStartProvider);
    final workEnd = ref.watch(calWorkEndProvider);
    final events = ref.watch(calVisibleProvider);
    final books = ref.watch(calBookByIdProvider);
    final base = days == 1 ? calDayOnly(anchor) : calRangeStart(anchor, CalView.week, weekStart);
    final today = calDayOnly(DateTime.now());
    final now = DateTime.now();

    final dayList = List.generate(days, (i) => base.add(Duration(days: i)));
    final allDay = events.where((e) => e.allDay).toList();

    return Column(children: [
      Container(
        color: Tb.pane(context),
        padding: const EdgeInsets.only(left: 52, right: 8, top: 6, bottom: 6),
        child: Row(
          children: dayList.map((d) {
            final isToday = d == today;
            return Expanded(
              child: Column(children: [
                Text(calWeekNames[d.weekday - 1],
                    style: TextStyle(fontSize: 10.5, color: Tb.muted(context))),
                const SizedBox(height: 2),
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isToday ? Tb.accent(context) : Colors.transparent,
                  ),
                  child: Text('${d.day}',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: isToday ? Colors.white : Tb.text(context))),
                ),
              ]),
            );
          }).toList(),
        ),
      ),
      if (allDay.isNotEmpty)
        Container(
          color: Tb.pane(context),
          padding: const EdgeInsets.fromLTRB(52, 0, 8, 6),
          child: Row(
            children: dayList.map((d) {
              final list = allDay
                  .where((e) => !e.start.isAfter(d) && e.end.isAfter(d))
                  .toList();
              return Expanded(
                child: Column(
                  children: list
                      .map((e) => Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: InkWell(
                              onTap: () => onOpen(e),
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                                decoration: BoxDecoration(
                                  color: (books[e.bookId]?.tint ?? Tb.accent(context)).withValues(alpha: .28),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                                child: Text(e.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600)),
                              ),
                            ),
                          ))
                      .toList(),
                ),
              );
            }).toList(),
          ),
        ),
      Divider(height: 1, color: Tb.border(context)),
      Expanded(
        child: Scrollbar(
          child: SingleChildScrollView(
            child: SizedBox(
              height: hourH * 24,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(
                  width: 52,
                  child: Column(
                    children: List.generate(24, (h) {
                      return SizedBox(
                        height: hourH,
                        child: Align(
                          alignment: Alignment.topRight,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 6, top: 2),
                            child: Text('${h.toString().padLeft(2, '0')}:00',
                                style: TextStyle(fontSize: 10, color: Tb.muted(context))),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                ...dayList.map((d) {
                  final items = events
                      .where((e) => !e.allDay && calDayOnly(e.start) == d)
                      .toList()
                    ..sort((a, b) => a.start.compareTo(b.start));
                  final cols = <List<CalEvent>>[];
                  for (final e in items) {
                    var placed = false;
                    for (final col in cols) {
                      if (col.every((x) => x.end.isBefore(e.start) || !x.start.isBefore(e.end))) {
                        col.add(e);
                        placed = true;
                        break;
                      }
                    }
                    if (!placed) cols.add([e]);
                  }
                  final colCount = cols.isEmpty ? 1 : cols.length;
                  return Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border(right: BorderSide(color: Tb.border(context), width: .6)),
                      ),
                      child: Stack(children: [
                        Column(
                          children: List.generate(24, (h) {
                            final work = h >= workStart.round() && h < workEnd.round();
                            return InkWell(
                              onTap: () => onCreateAt(DateTime(d.year, d.month, d.day, h)),
                              child: Container(
                                height: hourH,
                                decoration: BoxDecoration(
                                  color: work ? Tb.surface(context) : Tb.bg(context),
                                  border: Border(
                                    top: BorderSide(color: Tb.border(context), width: .5),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                        if (d == today)
                          Positioned(
                            top: (now.hour * 60 + now.minute) / 60 * hourH,
                            left: 0,
                            right: 0,
                            child: Row(children: [
                              Container(width: 7, height: 7, decoration: BoxDecoration(color: Tb.danger, shape: BoxShape.circle)),
                              Expanded(child: Container(height: 1.6, color: Tb.danger)),
                            ]),
                          ),
                        for (var ci = 0; ci < cols.length; ci++)
                          ...cols[ci].map((e) {
                            final top = (e.start.hour * 60 + e.start.minute) / 60 * hourH;
                            final h = (e.duration.inMinutes / 60 * hourH).clamp(20.0, hourH * 24);
                            final color = books[e.bookId]?.tint ?? Tb.accent(context);
                            return Positioned(
                              top: top,
                              height: h,
                              left: 2 + ci * (100 / colCount) * 0.01,
                              right: 2,
                              child: FractionallySizedBox(
                                widthFactor: 1 / colCount,
                                alignment: Alignment(-1 + 2 * ci / (colCount == 1 ? 1 : colCount - 1).clamp(1, 99), 0),
                                child: InkWell(
                                  onTap: () => onOpen(e),
                                  child: Container(
                                    margin: const EdgeInsets.only(right: 2),
                                    padding: const EdgeInsets.fromLTRB(5, 3, 4, 2),
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [color.withValues(alpha: .34), color.withValues(alpha: .16)],
                                      ),
                                      border: Border(left: BorderSide(color: color, width: 3)),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(e.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                      if (h > 34)
                                        Text('${calTime(e.start)}–${calTime(e.end)}',
                                            style: TextStyle(fontSize: 10, color: Tb.muted(context))),
                                      if (h > 56 && e.location.isNotEmpty)
                                        Text(e.location,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 10, color: Tb.muted(context))),
                                    ]),
                                  ),
                                ),
                              ),
                            );
                          }),
                      ]),
                    ),
                  );
                }),
              ]),
            ),
          ),
        ),
      ),
    ]);
  }
}

class CalAgendaView extends ConsumerWidget {
  final void Function(CalEvent) onOpen;
  const CalAgendaView({super.key, required this.onOpen});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(calVisibleProvider);
    final books = ref.watch(calBookByIdProvider);
    if (events.isEmpty) {
      return Center(child: Text('Событий в этом диапазоне нет', style: TextStyle(color: Tb.muted(context))));
    }
    final rows = <Widget>[];
    String? last;
    for (final e in events) {
      final key = MailDates.short(e.start);
      if (key != last) {
        last = key;
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
          child: Row(children: [
            Text(key, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Tb.accent(context))),
            const SizedBox(width: 8),
            Text(calWeekNames[e.start.weekday - 1],
                style: TextStyle(fontSize: 11, color: Tb.muted(context))),
          ]),
        ));
      }
      final color = books[e.bookId]?.tint ?? Tb.accent(context);
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
        child: InkWell(
          onTap: () => onOpen(e),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Tb.surface(context),
              border: Border.all(color: Tb.border(context)),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Row(children: [
              Container(width: 4, height: 34, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 10),
              SizedBox(
                width: 92,
                child: Text(e.allDay ? 'весь день' : '${calTime(e.start)}–${calTime(e.end)}',
                    style: TextStyle(fontSize: 11.5, color: Tb.muted(context))),
              ),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  if (e.location.isNotEmpty)
                    Text(e.location, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                ]),
              ),
              if (e.repeat != CalRepeat.none)
                Icon(Icons.repeat, size: 14, color: Tb.muted(context)),
              if (e.reminderMinutes >= 0)
                Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(Icons.notifications_active_outlined, size: 14, color: Tb.muted(context)),
                ),
            ]),
          ),
        ),
      ));
    }
    return Scrollbar(child: ListView(padding: const EdgeInsets.only(bottom: 24), children: rows));
  }
}
