import 'package:flutter_test/flutter_test.dart';
import 'package:nexusmail/services/smart_extract.dart';

void main() {
  test('код подтверждения рядом со словом', () {
    expect(SmartExtract.otp('Ваш код подтверждения: 482913'), '482913');
    expect(SmartExtract.otp('Verification code 771204 expires soon'), '771204');
  });

  test('отдельно стоящий шестизначный код', () {
    expect(SmartExtract.otp('Войдите: 902155 и продолжите'), '902155');
    expect(SmartExtract.otp('Обычное письмо без цифр'), isNull);
  });

  test('приглашение календаря разбирается', () {
    const ics = 'BEGIN:VCALENDAR\r\nMETHOD:REQUEST\r\nBEGIN:VEVENT\r\n'
        'SUMMARY:Планёрка\r\nDTSTART:20261210T150000Z\r\nDTEND:20261210T160000Z\r\n'
        'LOCATION:Переговорная 3\r\nORGANIZER:mailto:boss@corp.ru\r\nEND:VEVENT\r\nEND:VCALENDAR';
    final e = SmartExtract.ics(ics)!;
    expect(e.summary, 'Планёрка');
    expect(e.organizer, 'boss@corp.ru');
    expect(e.location, 'Переговорная 3');
    expect(e.method, 'REQUEST');
    expect(e.start, isNotNull);
    expect(e.end!.isAfter(e.start!), isTrue);
  });

  test('визитка разбирается', () {
    const vcf = 'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Иван Петров\r\n'
        'ORG:ООО Ромашка\r\nEMAIL;TYPE=WORK:ivan@romashka.ru\r\nTEL:+79990001122\r\nEND:VCARD';
    final v = SmartExtract.vcard(vcf)!;
    expect(v.name, 'Иван Петров');
    expect(v.email, 'ivan@romashka.ru');
    expect(v.phone, '+79990001122');
    expect(v.org, 'ООО Ромашка');
  });

  test('посторонний текст не даёт ложных карточек', () {
    expect(SmartExtract.ics('Просто письмо'), isNull);
    expect(SmartExtract.vcard('Просто письмо'), isNull);
  });
}
