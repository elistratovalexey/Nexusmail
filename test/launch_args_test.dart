import 'package:flutter_test/flutter_test.dart';
import 'package:nexusmail/services/launch_args.dart';

void main() {
  test('mailto разбирается полностью', () {
    final i = LaunchIntent.parse(['mailto:anna@example.com?subject=Привет%20мир&body=Текст%20письма'])!;
    expect(i.to, 'anna@example.com');
    expect(i.subject, 'Привет мир');
    expect(i.body, 'Текст письма');
    expect(i.screen, 'compose');
    expect(i.hasMail, isTrue);
  });

  test('mailto без параметров', () {
    final i = LaunchIntent.parse(['mailto:b@c.ru'])!;
    expect(i.to, 'b@c.ru');
    expect(i.subject, isNull);
  });

  test('ключи быстрых действий', () {
    expect(LaunchIntent.parse(['--calendar'])!.screen, 'calendar');
    expect(LaunchIntent.parse(['--search'])!.screen, 'search');
    expect(LaunchIntent.parse(['--compose'])!.screen, 'compose');
    expect(LaunchIntent.parse(['--unknown']), isNull);
    expect(LaunchIntent.parse([]), isNull);
  });
}
