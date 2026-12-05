import 'package:enough_mail/enough_mail.dart';
import '../models/account.dart';

class MailService {
  ImapClient? _imapClient;
  SmtpClient? _smtpClient;
  MailAccount? _currentAccount;

  bool get isConnected => _imapClient != null && _imapClient!.isConnected;

  // Подключение к IMAP
  Future<void> connectImap(MailAccount account) async {
    _currentAccount = account;
    _imapClient = ImapClient(
      highLogLevel: LogLevel.warning,
      logName: 'NexusMail-IMAP',
    );

    try {
      await _imapClient!.connect(
        account.imapHost,
        account.imapPort,
        isSecure: account.useSSL,
      );
      await _imapClient!.login(account.username, account.password);
      print('✅ Подключено к IMAP: ${account.imapHost}');
    } catch (e) {
      print('❌ Ошибка IMAP: $e');
      rethrow;
    }
  }

  // Получение списка папок
  Future<List<Mailbox>> fetchFolders() async {
    if (!isConnected) throw Exception('Не подключено к IMAP');

    try {
      final folders = await _imapClient!.listMailboxes();
      return folders;
    } catch (e) {
      print('❌ Ошибка получения папок: $e');
      rethrow;
    }
  }

  // Получение писем из папки
  Future<List<Message>> fetchMessages({
    String folderName = 'INBOX',
    int limit = 50,
  }) async {
    if (!isConnected) throw Exception('Не подключено к IMAP');

    try {
      final mailbox = await _imapClient!.selectMailbox(MailboxName(folderName));
      final totalMessages = mailbox.existsMessages ?? 0;

      if (totalMessages == 0) return [];

      final start = totalMessages > limit ? totalMessages - limit + 1 : 1;
      final sequence = MessageSequence.fromRange(start, totalMessages);

      final fetchResult = await _imapClient!.fetchMessages(
        sequence,
        [FetchMacro.full],
        items: [
          FetchItem.envelope,
          FetchItem.rfc822Size,
          FetchItem.flags,
          FetchItem.bodyStructure,
        ],
      );

      return fetchResult.messages;
    } catch (e) {
      print('❌ Ошибка получения писем: $e');
      rethrow;
    }
  }

  // Отправка письма через SMTP
  Future<void> sendEmail({
    required String to,
    required String subject,
    required String body,
  }) async {
    if (_currentAccount == null) throw Exception('Аккаунт не выбран');

    _smtpClient = SmtpClient('NexusMail');

    try {
      await _smtpClient!.connect(
        _currentAccount!.smtpHost,
        _currentAccount!.smtpPort,
        isSecure: _currentAccount!.useSSL,
      );

      final message = MimeMessage()
        ..from = [MailAddress(_currentAccount!.name, _currentAccount!.email)]
        ..recipients = [MailAddress('', to)]
        ..subject = subject
        ..text = body;

      await _smtpClient!.sendEmail(message);
      await _smtpClient!.quit();
      
      print('✅ Письмо отправлено на $to');
    } catch (e) {
      print('❌ Ошибка отправки: $e');
      rethrow;
    }
  }

  // Отключение
  Future<void> disconnect() async {
    await _imapClient?.logout();
    await _smtpClient?.quit();
    _imapClient = null;
    _smtpClient = null;
    _currentAccount = null;
  }
}
