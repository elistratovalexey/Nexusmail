import 'package:flutter_test/flutter_test.dart';
import 'package:nexusmail/services/launch_args.dart';

void main() {
  test('mailto со смешанной кодировкой разбирается', () {
    final i = LaunchIntent.parse(['mailto:anna@example.com?subject=Привет%20мир&body=Текст%20письма'])!;
    expect(i.to, 'anna@example.com');
    expect(i.subject, 'Привет мир');
    expect(i.body, 'Текст письма');
    expect(i.screen, 'compose');
    expect(i.hasMail, isTrue);
  });

  test('mailto полностью в процентах', () {
    final i = LaunchIntent.parse([
      'mailto:b@c.ru?subject=%D0%9F%D1%80%D0%B8%D0%B2%D0%B5%D1%82&body=%D0%A2%D0%B5%D0%BA%D1%81%D1%82'
    ])!;
    expect(i.to, 'b@c.ru');
    expect(i.subject, 'Привет');
    expect(i.body, 'Текст');
  });

  test('плюс означает пробел, адрес без параметров', () {
    final i = LaunchIntent.parse(['mailto:x@y.z?subject=Hello+world'])!;
    expect(i.subject, 'Hello world');
    expect(LaunchIntent.parse(['mailto:b@c.ru'])!.subject, isNull);
  });

  test('битые проценты не роняют разбор', () {
    final i = LaunchIntent.parse(['mailto:a@b.c?subject=100%25+%ZZ+готово'])!;
    expect(i.subject, '100% %ZZ готово');
  });

  test('ключи быстрых действий', () {
    expect(LaunchIntent.parse(['--calendar'])!.screen, 'calendar');
    expect(LaunchIntent.parse(['--search'])!.screen, 'search');
    expect(LaunchIntent.parse(['--compose'])!.screen, 'compose');
    expect(LaunchIntent.parse(['--unknown']), isNull);
    expect(LaunchIntent.parse([]), isNull);
  });
}
