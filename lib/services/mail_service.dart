import 'package:enough_mail/enough_mail.dart';
import '../models/account.dart';

class MailService {
  MailClient? _client;
  NexusMailAccount? _currentAccount;

  bool get isConnected => _client?.isConnected ?? false;

  MailAddress get _from {
    final a = _currentAccount!;
    return MailAddress(a.name, a.email);
  }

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

  Future<void> _select(String? folderPath) async {
    if (folderPath == null || folderPath.isEmpty || folderPath.toUpperCase() == 'INBOX') {
      await _client!.selectInbox();
    } else {
      await _client!.selectMailboxByPath(folderPath);
    }
  }

  Future<Mailbox?> _findTrash() async {
    final folders = await _client!.listMailboxes();
    for (final f in folders) {
      final p = f.path.toLowerCase();
      if (p.contains('trash') || p.contains('deleted') || p.contains('корзин')) return f;
    }
    return null;
  }

  Future<List<Mailbox>> fetchFolders() async {
    if (!isConnected) throw Exception('Not connected');
    return _client!.listMailboxes();
  }

  Future<List<MimeMessage>> fetchPage({String? folderPath, required int page, int pageSize = 30}) async {
    if (!isConnected) throw Exception('Not connected');
    await _select(folderPath);
    return _client!.fetchMessages(count: pageSize, page: page, fetchPreference: FetchPreference.envelope);
  }

  Future<MimeMessage> fetchFullMessage(MimeMessage message, {String? folderPath}) async {
    if (!isConnected) throw Exception('Not connected');
    await _select(folderPath);
    return _client!.fetchMessageContents(message, markAsSeen: true);
  }

  Future<void> setSeenBulk(List<MimeMessage> messages, bool seen, {String? folderPath}) async {
    if (!isConnected) throw Exception('Not connected');
    await _select(folderPath);
    for (final m in messages) {
      await _client!.flagMessage(m, isSeen: seen);
    }
  }

  Future<void> removeBulk(List<MimeMessage> messages, {String? folderPath}) async {
    if (!isConnected) throw Exception('Not connected');
    final trash = await _findTrash();
    await _select(folderPath);
    for (final m in messages) {
      if (trash != null) {
        await _client!.moveMessage(m, trash);
      } else {
        await _client!.deleteMessage(m);
      }
    }
  }

  Future<void> moveBulk(List<MimeMessage> messages, Mailbox target, {String? folderPath}) async {
    if (!isConnected) throw Exception('Not connected');
    await _select(folderPath);
    for (final m in messages) {
      await _client!.moveMessage(m, target);
    }
  }

  Future<void> saveDraft({required String to, required String subject, required String body}) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final builder = MessageBuilder()
      ..from = [_from]
      ..subject = subject
      ..text = body;
    if (to.trim().isNotEmpty) builder.to = [MailAddress('', to.trim())];
    await _client!.saveDraftMessage(builder.buildMimeMessage());
  }

  Future<void> sendEmail({required String to, required String subject, required String body}) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final builder = MessageBuilder()
      ..from = [_from]
      ..to = [MailAddress('', to)]
      ..subject = subject
      ..text = body;
    await _client!.sendMessageBuilder(builder);
  }

  Future<void> sendReply({required MimeMessage original, required String body, bool replyAll = false}) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final builder = MessageBuilder.prepareReplyToMessage(original, _from, replyAll: replyAll, quoteOriginalText: true);
    final quoted = builder.text ?? '';
    builder.text = quoted.isEmpty ? body : '$body\n\n$quoted';
    await _client!.sendMessageBuilder(builder);
  }

  Future<void> sendForward({required MimeMessage original, required String to, required String body}) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final builder = MessageBuilder.prepareForwardMessage(original, from: _from, quoteMessage: true, forwardAttachments: true);
    builder.to = [MailAddress('', to)];
    final quoted = builder.text ?? '';
    builder.text = quoted.isEmpty ? body : '$body\n\n$quoted';
    await _client!.sendMessageBuilder(builder);
  }

  Future<void> disconnect() async {
    await _client?.disconnect();
    _client = null;
    _currentAccount = null;
  }
}
