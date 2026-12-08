import 'package:flutter_test/flutter_test.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:nexusmail/services/dedupe.dart';
import 'package:nexusmail/services/mail_hub.dart';
import 'package:nexusmail/providers/mail_providers.dart';

MimeMessage mk(int uid, String acc, {String subject = 'Тема', String from = 'a@b.c'}) {
  final m = MimeMessage()..uid = uid;
  m.addHeader('Subject', subject);
  m.addHeader('From', from);
  tagAccount(m, acc);
  return m;
}

void main() {
  test('одинаковые письма одного ящика схлопываются', () {
    final list = [mk(1, 'a'), mk(1, 'a'), mk(1, 'a'), mk(2, 'a')];
    expect(dedupeMessages(list).length, 2);
  });

  test('одинаковые UID разных ящиков остаются разными', () {
    final list = [mk(1, 'a'), mk(1, 'b'), mk(1, 'c')];
    expect(dedupeMessages(list).length, 3);
  });

  test('шесть копий одного письма дают одну запись', () {
    final list = List.generate(6, (_) => mk(7, 'acc'));
    final out = dedupeMessages(list);
    expect(out.length, 1);
    expect(out.map(msgKey).toSet().length, 1);
  });

  test('без uid сигнатура строится по теме, отправителю и дате', () {
    final a = MimeMessage()..addHeader('Subject', 'X');
    final b = MimeMessage()..addHeader('Subject', 'X');
    expect(mailSignature(a), mailSignature(b));
    expect(dedupeMessages([a, b]).length, 1);
  });

  test('порядок сохраняется: остаётся первое вхождение', () {
    final first = mk(5, 'a', subject: 'Первое');
    final list = [first, mk(5, 'a', subject: 'Второе')];
    expect(identical(dedupeMessages(list).first, first), isTrue);
  });
}
