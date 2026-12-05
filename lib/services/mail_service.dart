import 'package:enough_mail/enough_mail.dart';
import 'package:enough_mail/imap_client.dart';

class MailService {
  late ImapClient _imapClient;

  // Подключение к серверу
  Future<void> connect(String host, int port, String username, String password) async {
    _imapClient = ImapClient(highLogLevel: LogLevel.warning, logName: 'NexusMail');
    
    final discovery = await MailAccount.from(username, password, host);
    final config = discovery.imapConfig;
    
    await _imapClient.connect(config.server.host, config.server.port, 
        isSecure: config.server.isSecure);
    await _imapClient.login(username, password);
  }

  // Получение списка писем из INBOX
  Future<List<Message>> fetchInbox() async {
    final mailbox = await _imapClient.selectMailbox(MailboxName.inbox);
    final sequence = MessageSequence.fromRange(
        mailbox.existsMessages - 19, mailbox.existsMessages); // Последние 20 писем
        
    final fetchResult = await _imapClient.fetchMessages(
      sequence, 
      [FetchMacro.full], 
      items: [
        FetchItem.envelope,
        FetchItem.rfc822Size,
        FetchItem.flags,
      ],
    );
    
    return fetchResult.messages.map((msg) => msg.decodeTextBody()).toList();
  }

  // Отправка письма (SMTP)
  Future<void> sendMail(String from, String to, String subject, String body) async {
    // Для SMTP используется отдельный SmtpClient из enough_mail
    final smtpClient = SmtpClient('NexusMail');
    // ... логика подключения и отправки через SmtpClient
  }
}
