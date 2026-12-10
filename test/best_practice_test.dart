import 'package:flutter_test/flutter_test.dart';
import 'package:nexusmail/services/labels_store.dart';
import 'package:nexusmail/services/sender_policy_store.dart';
import 'package:nexusmail/services/calendar_store.dart';
import 'package:nexusmail/models/calendar_event.dart';
import 'package:nexusmail/ui/components/command_palette.dart';

void main() {
  test('метки сериализуются', () {
    const l = MailLabel(id: 'x', name: 'Проект', color: 0xFF112233);
    final back = MailLabel.fromJson(l.toJson());
    expect(back.name, 'Проект');
    expect(back.color, 0xFF112233);
    expect(LabelsStore.defaults().length, greaterThanOrEqualTo(5));
  });

  test('политика отправителей различает статусы', () {
    const p = SenderPolicy(vip: {'a@x.ru'}, blocked: {'b@x.ru'});
    expect(p.known('A@x.ru'), isTrue);
    expect(p.known('b@x.ru'), isTrue);
    expect(p.known('new@x.ru'), isFalse);
    final back = SenderPolicy.fromJson(p.toJson());
    expect(back.vip.contains('a@x.ru'), isTrue);
    expect(back.blocked.contains('b@x.ru'), isTrue);
  });

  test('облако календарей v2 хранит книги, события, источники и параметры', () {
    final body = CalendarStore.encodeCloudV2(
      books: const [CalBook(id: 'cd-1', name: 'Работа', color: 0xFF4C6EF5, source: 'caldav')],
      events: [CalEvent(id: 'e1', bookId: 'cd-1', title: 'Встреча',
          start: DateTime(2026, 12, 10, 10), end: DateTime(2026, 12, 10, 11), updatedAt: DateTime(2026, 12, 1))],
      sources: [{'id': 's1', 'accountId': 'a1', 'url': 'https://caldav.yandex.ru/'}],
      prefs: {'weekStart': 1, 'hourHeight': 60},
    );
    final d = CalendarStore.decodeCloudV2(body);
    expect((d['books'] as List).length, 1);
    expect((d['events'] as List).length, 1);
    expect((d['sources'] as List).length, 1);
    expect((d['prefs'] as Map)['hourHeight'], 60);
  });

  test('нечёткий поиск палитры находит команду', () {
    expect(fuzzyScore('кален', 'Календарь'), greaterThan(0));
    expect(fuzzyScore('клд', 'Календарь'), greaterThan(0));
    expect(fuzzyScore('xyz', 'Календарь'), -1);
    expect(paletteCommands().length, greaterThanOrEqualTo(15));
  });
}
