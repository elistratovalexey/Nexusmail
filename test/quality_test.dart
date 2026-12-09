import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:nexusmail/models/account.dart';
import 'package:nexusmail/services/secrets_vault.dart';
import 'package:nexusmail/services/mime_builder.dart';

NexusMailAccount acc(String email, {String pass = 'p', DateTime? at}) => NexusMailAccount(
      id: email, name: 'N', email: email, imapHost: 'i', imapPort: 993,
      smtpHost: 's', smtpPort: 465, username: email, password: pass,
      updatedAtMs: at?.millisecondsSinceEpoch ?? 0,
    );

void main() {
  test('хранилище паролей: шифрование и расшифровка', () {
    final body = SecretsVault.encrypt([acc('a@b.c', pass: 'SECRET')], 'фраза-пароль');
    expect(body.contains('SECRET'), isFalse);
    final rows = SecretsVault.decrypt(body, 'фраза-пароль');
    expect(rows.single['password'], 'SECRET');
    expect(rows.single['email'], 'a@b.c');
  });

  test('неверная фраза не открывает файл', () {
    final body = SecretsVault.encrypt([acc('a@b.c')], 'правильная');
    expect(() => SecretsVault.decrypt(body, 'неправильная'), throwsA(isA<Object>()));
  });

  test('подпись с картинкой даёт multipart/related и Content-ID', () async {
    final dir = await Directory.systemTemp.createTemp('nxsig');
    final img = File('${dir.path}/sig.png');
    await img.writeAsBytes([137, 80, 78, 71, 13, 10, 26, 10]);
    final msg = await MimeComposer.build(
      from: MailAddress('A', 'a@b.c'),
      to: [MailAddress('', 'x@y.z')],
      subject: 'Тема',
      body: 'Текст',
      signatureText: 'С уважением',
      signatureImagePath: img.path,
    );
    final raw = msg.renderMessage();
    expect(raw.contains('multipart/related'), isTrue);
    expect(raw.contains('Content-ID: <nexus-signature>'), isTrue);
    expect(raw.contains('text/html'), isTrue);
    await dir.delete(recursive: true);
  });

  test('свежесть аккаунта сравнивается корректно', () {
    final old = acc('a@b.c', at: DateTime(2026, 1, 1));
    final fresh = acc('a@b.c', at: DateTime(2026, 6, 1));
    expect(fresh.updatedAt.isAfter(old.updatedAt), isTrue);
    expect(old.copyWith(password: 'x').updatedAt, old.updatedAt);
  });

  test('в облако не уходят пароль и локальный путь картинки', () {
    final a = acc('a@b.c').copyWith(signature: 'sig', signatureImage: '/tmp/sig.png');
    final j = a.toCloudJson();
    expect(j.containsKey('password'), isFalse);
    expect(j.containsKey('signatureImage'), isFalse);
    expect(j['signature'], 'sig');
  });
}
