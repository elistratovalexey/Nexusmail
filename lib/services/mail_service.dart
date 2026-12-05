import 'package:enough_mail/enough_mail.dart';

class MailService {
  ImapClient? _imapClient;

  // Подключение к серверу
  Future<void> connect(String host, int port, String username, String password, {bool isSecure = true}) async {
    _imapClient = ImapClient(highLogLevel: LogLevel.warning, logName: 'NexusMail');
    
    await _imapClient!.connect(host, port, isSecure: isSecure);
    await _imapClient!.login(username, password);
    print('✅ Успешное подключение к IMAP: $host');
  }

  // Получение списка писем из INBOX
  Future<List<Message>> fetchInbox() async {
    if (_imapClient == null) throw Exception('IMAP клиент не подключен');

    final mailbox = await _imapClient!.selectMailbox(MailboxName.inbox);
    final totalMessages = mailbox.existsMessages ?? 0;
    
    if (totalMessages == 0) return [];

    // Берем последние 20 писем, но не меньше 1
    final start = totalMessages > 20 ? totalMessages - 19 : 1;
    final sequence = MessageSequence.fromRange(start, totalMessages);
    
    final fetchResult = await _imapClient!.fetchMessages(
      sequence, 
      [FetchMacro.full], 
      items: [FetchItem.envelope, FetchItem.rfc822Size, FetchItem.flags],
    );
    
    return fetchResult.messages;
  }

  // Безопасное отключение
  Future<void> disconnect() async {
    if (_imapClient != null) {
      await _imapClient!.logout();
      _imapClient = null;
    }
  }
}
