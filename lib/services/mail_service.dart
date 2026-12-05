import 'package:enough_mail/enough_mail.dart';
import '../models/account.dart';

class MailService {
  MailClient? _client;
  NexusMailAccount? _currentAccount;

  bool get isConnected => _client?.isConnected ?? false;

  Future<void> connect(NexusMailAccount account) async {
    _currentAccount = account;
    final socket = account.useSSL ? SocketType.ssl : SocketType.starttls;
    final mailAccount = MailAccount.fromManualSettings(
      name: account.name,
      email: account.email,
      incomingHost: account.imapHost,
      outgoingHost: account.smtpHost,
      password: account.password,
      userName: account.name,
      loginName: account.username,
      incomingPort: account.imapPort,
      outgoingPort: account.smtpPort,
      incomingSocketType: socket,
      outgoingSocketType: socket,
    );
    _client = MailClient(mailAccount, isLogEnabled: false);
    await _client!.connect();
  }

  Future<List<Mailbox>> fetchFolders() async {
    if (!isConnected) throw Exception('Not connected');
    return _client!.listMailboxes();
  }

  Future<List<MimeMessage>> fetchMessages({int count = 30}) async {
    if (!isConnected) throw Exception('Not connected');
    await _client!.selectInbox();
    return _client!.fetchMessages(count: count);
  }

  Future<MimeMessage> fetchFullMessage(MimeMessage message) async {
    if (!isConnected) throw Exception('Not connected');
    await _client!.selectInbox();
    return _client!.fetchMessageContents(message);
  }

  Future<void> sendEmail({required String to, required String subject, required String body}) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final builder = MessageBuilder()
      ..from = [MailAddress(_currentAccount!.name, _currentAccount!.email)]
      ..to = [MailAddress('', to)]
      ..subject = subject
      ..text = body;
    await _client!.sendMessageBuilder(builder);
  }

  Future<void> disconnect() async {
    await _client?.disconnect();
    _client = null;
    _currentAccount = null;
  }
}
