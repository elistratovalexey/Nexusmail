import 'package:enough_mail/enough_mail.dart';
import '../models/account.dart';

class MailService {
  MailClient? _client;
  NexusMailAccount? _currentAccount;

  bool get isConnected => _client?.isConnected ?? false;

  // Подключение через MailClient (high-level API)
  Future<void> connect(NexusMailAccount account) async {
    _currentAccount = account;

    final mailAccount = MailAccount(
      account.name,
      account.username,
      account.password,
      ServerSettings(account.imapHost, account.imapPort, isSecure: account.useSSL),
      ServerSettings(account.smtpHost, account.smtpPort, isSecure: account.useSSL),
      emailAddress: account.email,
    );

    _client = MailClient(mailAccount, isLogEnabled: false);
    await _client!.connect();
    print('✅ Подключено: ${account.email}');
  }

  // Список папок
  Future<List<Mailbox>> fetchFolders() async {
    if (!isConnected) throw Exception('Не подключено');
    return await _client!.listMailboxes();
  }

  // Получение писем (последние count штук из INBOX)
  Future<List<MimeMessage>> fetchMessages({int count = 20}) async {
    if (!isConnected) throw Exception('Не подключено');
    return await _client!.fetchMessages(count: count);
  }

  // Отправка письма
  Future<void> sendEmail({
    required String to,
    required String subject,
    required String body,
  }) async {
    if (!isConnected || _currentAccount == null) throw Exception('Не подключено');

    final builder = MessageBuilder()
      ..from = [MailAddress(_currentAccount!.name, _currentAccount!.email)]
      ..to = [MailAddress(null, to)]
      ..subject = subject
      ..text = body;

    final message = await _client!.buildMimeMessageWithRecommendedTextEncoding(builder);
    if (message != null) {
      await _client!.sendMessage(message);
      print('✅ Отправлено на $to');
    }
  }

  // Отключение
  Future<void> disconnect() async {
    await _client?.disconnect();
    _client = null;
    _currentAccount = null;
  }
}
