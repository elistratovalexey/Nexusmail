import 'dart:io';
import 'package:enough_mail/enough_mail.dart';
import '../models/account.dart';
import 'message_store.dart';
import 'mail_hub.dart';
import 'mime_builder.dart';
import 'outbox_store.dart';

class MailService {
  MailClient? _client;
  NexusMailAccount? _currentAccount;

  bool get isConnected => _client?.isConnected ?? false;
  NexusMailAccount? get currentAccount => _currentAccount;

  MailAddress get _from {
    final a = _currentAccount!;
    return MailAddress(a.name, a.email);
  }

  List<MailAddress> _parse(String raw) => raw
      .split(RegExp(r'[,;]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .map((e) => MailAddress('', e))
      .toList();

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

  Future<List<Mailbox>> fetchFolders() async {
    if (!isConnected) throw Exception('Not connected');
    return _client!.listMailboxes();
  }

  Future<void> createFolder(String name) async {
    if (!isConnected) throw Exception('Not connected');
    await _client!.createMailbox(name);
  }

  Future<void> deleteFolder(Mailbox folder) async {
    if (!isConnected) throw Exception('Not connected');
    await _client!.deleteMailbox(folder);
  }

  Future<List<MimeMessage>> fetchPage({String? folderPath, required int page, int pageSize = 30}) async {
    if (!isConnected) throw Exception('Not connected');
    await _select(folderPath);
    final list = await _client!.fetchMessages(
        count: pageSize, page: page, fetchPreference: FetchPreference.envelope);
    final id = _currentAccount?.id ?? '';
    for (final m in list) {
      tagAccount(m, id);
    }
    return list;
  }

  Future<MimeMessage> fetchFullMessage(MimeMessage message, {String? folderPath}) async {
    if (!isConnected) throw Exception('Not connected');
    await _select(folderPath);
    return _client!.fetchMessageContents(message, markAsSeen: true);
  }

  Future<StoredMessage> openMessage(MimeMessage message,
      {String? folderPath, bool forceRefresh = false}) async {
    final account = _currentAccount?.id ?? 'none';
    final id = MessageStore.msgId(message);
    if (!forceRefresh) {
      final cached = await MessageStore.load(account, folderPath, id);
      if (cached != null) return cached;
    }
    if (!isConnected) {
      final cached = await MessageStore.load(account, folderPath, id);
      if (cached != null) return cached;
      throw Exception('Нет сети и нет сохранённой копии письма');
    }
    await _select(folderPath);
    final full = await _client!.fetchMessageContents(message, markAsSeen: true);
    return MessageStore.save(account, folderPath, full);
  }

  Future<String> ensureAttachmentFile(MimeMessage message, StoredAttachment a,
      {String? folderPath}) async {
    if (a.exists) return a.path;
    final stored = await openMessage(message, folderPath: folderPath, forceRefresh: true);
    for (final e in stored.attachments) {
      if (e.fetchId == a.fetchId && e.exists) return e.path;
    }
    throw Exception('Файл вложения недоступен');
  }

  String cachedEml(StoredMessage s) {
    final b = StringBuffer()
      ..writeln('From: ${s.fromName} <${s.fromEmail}>')
      ..writeln('Subject: ${s.subject}')
      ..writeln('Date: ${s.date}')
      ..writeln('MIME-Version: 1.0')
      ..writeln('Content-Type: text/plain; charset=utf-8')
      ..writeln()
      ..writeln(s.plain);
    return b.toString();
  }

  Future<void> setSeenBulk(List<MimeMessage> messages, bool seen, {String? folderPath}) async {
    if (!isConnected) throw Exception('Not connected');
    await _select(folderPath);
    for (final m in messages) {
      await _client!.flagMessage(m, isSeen: seen);
    }
  }

  Future<void> setFlaggedBulk(List<MimeMessage> messages, bool flagged, {String? folderPath}) async {
    if (!isConnected) throw Exception('Not connected');
    await _select(folderPath);
    for (final m in messages) {
      await _client!.flagMessage(m, isFlagged: flagged);
    }
  }

  Future<void> removeBulk(List<MimeMessage> messages, {String? folderPath}) async {
    if (!isConnected) throw Exception('Нет подключения к серверу');
    if (messages.isEmpty) return;

    final folders = await _client!.listMailboxes();
    Mailbox? trash;
    for (final f in folders) {
      final p = f.path.toLowerCase();
      if (p.contains('trash') || p.contains('deleted') || p.contains('корзин')) {
        trash = f;
        break;
      }
    }

    final current = folderPath ?? 'INBOX';
    final cl = current.toLowerCase();
    final inTrash = cl.contains('trash') || cl.contains('deleted') || cl.contains('корзин');
    final canMove = trash != null && !inTrash && trash.path != current;

    await _select(folderPath);

    for (final m in messages) {
      Object? lastError;
      var done = false;

      if (canMove) {
        try {
          await _client!.moveMessage(m, trash);
          done = true;
        } catch (e) {
          lastError = e;
        }
      }

      if (!done) {
        try {
          await _select(folderPath);
          await _client!.deleteMessage(m, expunge: true);
          done = true;
        } catch (e) {
          lastError = e;
        }
      }

      if (!done) {
        try {
          await _select(folderPath);
          final fresh = await _client!.fetchMessages(
            count: 100,
            page: 1,
            fetchPreference: FetchPreference.envelope,
          );
          MimeMessage? match;
          for (final f in fresh) {
            if (m.uid != null && f.uid == m.uid) {
              match = f;
              break;
            }
            if (m.uid == null && f.sequenceId == m.sequenceId) {
              match = f;
              break;
            }
          }
          if (match != null) {
            if (canMove) {
              await _client!.moveMessage(match, trash);
            } else {
              await _client!.deleteMessage(match, expunge: true);
            }
            done = true;
          }
        } catch (e) {
          lastError = e;
        }
      }

      if (!done) {
        throw Exception('Не удалось удалить письмо (id ${m.uid ?? m.sequenceId}): $lastError');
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

  Future<void> purgeBulk(List<MimeMessage> messages, {String? folderPath}) async {
    if (!isConnected) throw Exception('Not connected');
    await _select(folderPath);
    for (final m in messages) {
      await _client!.deleteMessage(m, expunge: true);
    }
  }

  Future<void> deleteDraft(MimeMessage message, {String? folderPath}) async {
    if (!isConnected) throw Exception('Not connected');
    await _select(folderPath);
    await _client!.deleteMessage(message, expunge: true);
  }

  Future<void> saveDraft({
    required String to,
    String cc = '',
    String bcc = '',
    required String subject,
    required String body,
  }) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final builder = MessageBuilder()
      ..from = [_from]
      ..subject = subject
      ..text = body;
    final t = _parse(to);
    final c = _parse(cc);
    final b = _parse(bcc);
    if (t.isNotEmpty) builder.to = t;
    if (c.isNotEmpty) builder.cc = c;
    if (b.isNotEmpty) builder.bcc = b;
    await _client!.saveDraftMessage(builder.buildMimeMessage());
  }

  Future<void> sendEmail({
    required String to,
    String cc = '',
    String bcc = '',
    required String subject,
    required String body,
  }) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final builder = MessageBuilder()
      ..from = [_from]
      ..to = _parse(to)
      ..subject = subject
      ..text = body;
    final c = _parse(cc);
    final b = _parse(bcc);
    if (c.isNotEmpty) builder.cc = c;
    if (b.isNotEmpty) builder.bcc = b;
    await _client!.sendMessageBuilder(builder);
  }

  Future<void> sendReply({
    required MimeMessage original,
    required String body,
    bool replyAll = false,
    String? quotedText,
  }) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final builder = MessageBuilder.prepareReplyToMessage(
      original,
      _from,
      replyAll: replyAll,
      quoteOriginalText: quotedText == null,
    );
    final quoted = quotedText ?? builder.text ?? '';
    builder.text = quoted.isEmpty ? body : '$body\n\n$quoted';
    await _client!.sendMessageBuilder(builder);
  }

  Future<void> sendForward({
    required MimeMessage original,
    required String to,
    String cc = '',
    String bcc = '',
    required String body,
    String? quotedText,
  }) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final builder = MessageBuilder.prepareForwardMessage(
      original,
      from: _from,
      quoteMessage: quotedText == null,
      forwardAttachments: true,
    );
    builder.to = _parse(to);
    final c = _parse(cc);
    final b = _parse(bcc);
    if (c.isNotEmpty) builder.cc = c;
    if (b.isNotEmpty) builder.bcc = b;
    final quoted = quotedText ?? builder.text ?? '';
    builder.text = quoted.isEmpty ? body : '$body\n\n$quoted';
    await _client!.sendMessageBuilder(builder);
  }


  Future<void> sendComposed({
    required String to,
    String cc = '',
    String bcc = '',
    required String subject,
    required String body,
    List<OutgoingAttachment> attachments = const [],
    String? inReplyTo,
    String signatureText = '',
    String signatureImagePath = '',
  }) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final msg = await MimeComposer.build(
      from: _from,
      to: _parse(to),
      cc: _parse(cc),
      bcc: _parse(bcc),
      subject: subject,
      body: body,
      files: attachments,
      inReplyTo: inReplyTo,
      signatureText: signatureText,
      signatureImagePath: signatureImagePath,
    );
    await _client!.sendMessage(msg);
  }

  Future<void> saveComposedDraft({
    required String to,
    String cc = '',
    String bcc = '',
    required String subject,
    required String body,
    List<OutgoingAttachment> attachments = const [],
  }) async {
    if (!isConnected || _currentAccount == null) throw Exception('Not connected');
    final msg = await MimeComposer.build(
      from: _from,
      to: _parse(to),
      cc: _parse(cc),
      bcc: _parse(bcc),
      subject: subject,
      body: body,
      files: attachments,
    );
    await _client!.saveDraftMessage(msg);
  }


  Future<void> sendQueued(OutboxItem item) async {
    if (!isConnected) throw Exception('Нет подключения');
    final text = await File(item.path).readAsString();
    final msg = MimeMessage.parseFromText(text);
    await _client!.sendMessage(msg);
  }

  Future<void> disconnect() async {
    await _client?.disconnect();
    _client = null;
    _currentAccount = null;
  }
}
