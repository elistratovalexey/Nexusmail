import 'package:flutter_test/flutter_test.dart';
import 'package:nexusmail/models/calendar_event.dart';
import 'package:nexusmail/services/calendar_store.dart';

void main() {
  final base = DateTime(2026, 12, 10, 10);
  CalEvent mk({CalRepeat rep = CalRepeat.none, bool allDay = false}) => CalEvent(
        id: 'e1', bookId: 'work', title: 'Планёрка',
        start: base, end: base.add(const Duration(minutes: 30)),
        allDay: allDay, repeat: rep, updatedAt: DateTime(2026, 12, 1),
      );

  test('ICS round-trip сохраняет ключевые поля', () {
    final src = mk();
    final ics = CalendarStore.exportIcs([src]);
    final back = CalendarStore.importIcs(ics, 'work');
    expect(back.length, 1);
    expect(back.first.title, 'Планёрка');
    expect(back.first.start.toUtc(), src.start.toUtc());
    expect(back.first.end.toUtc(), src.end.toUtc());
  });

  test('повтор разворачивается в диапазоне', () {
    final e = mk(rep: CalRepeat.weekly);
    final occ = e.expand(DateTime(2026, 12, 1), DateTime(2027, 1, 15));
    expect(occ.length, greaterThanOrEqualTo(5));
    expect(occ.every((o) => o.duration == const Duration(minutes: 30)), isTrue);
  });

  test('без повтора событие вне диапазона не попадает', () {
    final e = mk();
    expect(e.expand(DateTime(2027, 1, 1), DateTime(2027, 2, 1)), isEmpty);
    expect(e.expand(DateTime(2026, 12, 10), DateTime(2026, 12, 11)).length, 1);
  });

  test('событие на весь день импортируется как allDay', () {
    final e = mk(allDay: true);
    final back = CalendarStore.importIcs(CalendarStore.exportIcs([e]), 'work');
    expect(back.first.allDay, isTrue);
  });

  test('посев даёт наполненный календарь', () {
    final seed = CalendarStore.seed();
    expect(seed.length, greaterThanOrEqualTo(8));
  });
}
