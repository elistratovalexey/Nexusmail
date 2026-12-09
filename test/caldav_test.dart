import 'package:flutter_test/flutter_test.dart';
import 'package:nexusmail/services/caldav_service.dart';
import 'package:nexusmail/services/calendar_store.dart';

void main() {
  test('пресеты CalDAV по домену почты', () {
    expect(CalDavService.presetFor('user@yandex.ru'), 'https://caldav.yandex.ru/');
    expect(CalDavService.presetFor('user@mail.ru'), 'https://caldav.mail.ru/');
    expect(CalDavService.presetFor('user@bk.ru'), 'https://caldav.mail.ru/');
    expect(CalDavService.presetFor('user@corp.example'), '');
  });

  test('событие из ответа сервера импортируется в календарь', () {
    const ics = 'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nBEGIN:VEVENT\r\n'
        'UID:srv-1\r\nSUMMARY:Созвон\r\nDTSTART:20261211T090000Z\r\nDTEND:20261211T093000Z\r\n'
        'END:VEVENT\r\nEND:VCALENDAR';
    final events = CalendarStore.importIcs(ics, 'cd-test');
    expect(events.length, 1);
    expect(events.first.id, 'srv-1');
    expect(events.first.bookId, 'cd-test');
    expect(events.first.title, 'Созвон');
  });

  test('конфиг требует адрес и логин', () {
    expect(const CalDavConfig(url: '', user: 'a', password: 'b').ok, isFalse);
    expect(const CalDavConfig(url: 'https://x', user: '', password: 'b').ok, isFalse);
    expect(const CalDavConfig(url: 'https://x', user: 'a', password: 'b').ok, isTrue);
  });
}
