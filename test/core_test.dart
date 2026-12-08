import 'package:flutter_test/flutter_test.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:nexusmail/services/mail_dates.dart';
import 'package:nexusmail/services/html_sanitizer.dart';
import 'package:nexusmail/services/backup_service.dart';
import 'package:nexusmail/services/mime_builder.dart';
import 'package:nexusmail/services/mail_hub.dart';
import 'package:nexusmail/models/account.dart';
import 'package:nexusmail/models/contact.dart';
import 'package:nexusmail/models/mail_rule.dart';
import 'package:nexusmail/models/cached_mail.dart';
import 'package:nexusmail/providers/mail_providers.dart';

void main() {
  group('MailDates', () {
    test('формат DD-MM-YY', () {
      final d = DateTime(2026, 12, 7, 17, 16);
      expect(MailDates.short(d), '07-12-26');
      expect(MailDates.full(d), '07-12-26 17:16');
    });
    test('разбор нового и старого формата', () {
      expect(MailDates.parseAny('07-12-26 17:16'), DateTime(2026, 12, 7, 17, 16));
      expect(MailDates.parseAny('2026-12-07 17:16'), DateTime(2026, 12, 7, 17, 16));
      expect(MailDates.parseAny('мусор'), isNull);
    });
    test('сортировка не ломается после смены формата', () {
      final a = MailDates.parseAny('01-01-26 00:00')!;
      final b = MailDates.parseAny('07-12-26 00:00')!;
      expect(b.isAfter(a), isTrue);
    });
  });

  group('HtmlSanitizer', () {
    const src = '<p onclick="x()">Hi</p><script>bad()</script>'
        '<iframe src="http://e"></iframe><img src="https://t/p.gif">';
    test('активное содержимое вырезается всегда', () {
      final out = HtmlSanitizer.strip(src, blockRemote: false);
      expect(out.contains('script'), isFalse);
      expect(out.contains('iframe'), isFalse);
      expect(out.contains('onclick'), isFalse);
    });
    test('трекеры блокируются только в режиме блокировки', () {
      expect(HtmlSanitizer.strip(src, blockRemote: true).contains('<img'), isFalse);
      expect(HtmlSanitizer.strip(src, blockRemote: false).contains('<img'), isTrue);
    });
    test('детектор удалённых картинок', () {
      expect(HtmlSanitizer.hasRemoteImages('<img src="https://a/b.png">'), isTrue);
      expect(HtmlSanitizer.hasRemoteImages('<p>без картинок</p>'), isFalse);
    });
  });

  group('Ключи и переписки', () {
    test('threadKey снимает Re/Fwd/Ответ', () {
      final m = MimeMessage();
      m.addHeader('Subject', 'Re: Fwd: Отчёт за месяц');
      expect(threadKey(m), 'отчёт за месяц');
    });
    test('msgKey различает аккаунты с одинаковым UID', () {
      final a = MimeMessage()..uid = 7;
      final b = MimeMessage()..uid = 7;
      tagAccount(a, 'acc1');
      tagAccount(b, 'acc2');
      expect(msgKey(a) == msgKey(b), isFalse);
      expect(accountOf(a), 'acc1');
    });
  });

  group('Резервная копия', () {
    test('пароли не попадают в копию и восстанавливаются пустыми', () {
      final acc = NexusMailAccount(
        id: '1', name: 'A', email: 'a@b.c', imapHost: 'i', imapPort: 993,
        smtpHost: 's', smtpPort: 465, username: 'u', password: 'SECRET');
      final body = BackupService.encode(accounts: [acc], contacts: const [], rules: const [], settings: {'x': 1});
      expect(body.contains('SECRET'), isFalse);
      final d = BackupService.decode(body);
      expect(d.accounts.single.password, '');
      expect(d.accounts.single.email, 'a@b.c');
      expect(d.settings['x'], 1);
    });
    test('контакты и правила переживают round-trip', () {
      final c = Contact(id: 'c1', name: 'Иван', email: 'i@b.c', updatedAt: DateTime(2026, 1, 1));
      final r = MailRule(id: 'r1', contains: 'shop', action: 'move', targetFolder: 'Archive');
      final body = BackupService.encode(accounts: const [], contacts: [c], rules: [r], settings: const {});
      final d = BackupService.decode(body);
      expect(d.contacts.single.name, 'Иван');
      expect(d.rules.single.targetFolder, 'Archive');
    });
  });

  group('MIME', () {
    test('письмо собирается и разбирается обратно', () async {
      final msg = await MimeComposer.build(
        from: MailAddress('Алексей', 'a@b.c'),
        to: [MailAddress('', 'x@y.z')],
        subject: 'Привет мир',
        body: 'Строка один\nСтрока два',
      );
      msg.parse();
      expect(msg.decodeSubject(), 'Привет мир');
      expect(msg.decodeTextPlainPart()!.contains('Строка два'), isTrue);
      expect(msg.renderMessage().contains('MIME-Version'), isTrue);
    });
    test('определение MIME по расширению', () {
      expect(MimeComposer.mimeFor('a.pdf'), 'application/pdf');
      expect(MimeComposer.mimeFor('a.PNG'), 'image/png');
      expect(MimeComposer.mimeFor('a.unknown'), 'application/octet-stream');
    });
  });

  group('Модели', () {
    test('CachedMail round-trip', () {
      const c = CachedMail(uid: 5, account: 'a', subject: 's', fromName: 'n', fromEmail: 'e', date: '07-12-26 17:16', seen: true);
      final r = CachedMail.fromJson(c.toJson());
      expect(r.uid, 5);
      expect(r.account, 'a');
      expect(r.seen, isTrue);
    });
    test('MailRule round-trip', () {
      const r = MailRule(id: '1', contains: 'x', action: 'flag', enabled: false);
      final j = MailRule.fromJson(r.toJson());
      expect(j.enabled, isFalse);
      expect(j.action, 'flag');
    });
  });
}
