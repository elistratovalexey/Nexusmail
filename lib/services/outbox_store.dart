import 'dart:convert';
import 'dart:io';
import 'package:enough_mail/enough_mail.dart';
import 'package:path_provider/path_provider.dart';
import 'mime_builder.dart';

class OutboxItem {
  final String id;
  final String accountId;
  final String subject;
  final String to;
  final DateTime createdAt;
  final int attempts;
  final String lastError;
  final int size;
  final String path;
  final DateTime? sendAfter;

  const OutboxItem({
    required this.id,
    required this.accountId,
    required this.subject,
    required this.to,
    required this.createdAt,
    required this.attempts,
    required this.lastError,
    required this.size,
    required this.path,
    this.sendAfter,
  });

  OutboxItem copyWith({int? attempts, String? lastError, DateTime? sendAfter, bool clearSchedule = false}) => OutboxItem(
        id: id,
        accountId: accountId,
        subject: subject,
        to: to,
        createdAt: createdAt,
        attempts: attempts ?? this.attempts,
        lastError: lastError ?? this.lastError,
        size: size,
        path: path,
        sendAfter: clearSchedule ? null : (sendAfter ?? this.sendAfter),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'accountId': accountId,
        'subject': subject,
        'to': to,
        'createdAt': createdAt.toIso8601String(),
        'attempts': attempts,
        'lastError': lastError,
        'size': size,
        'path': path,
        'sendAfter': sendAfter?.toIso8601String(),
      };

  factory OutboxItem.fromJson(Map<String, dynamic> j) => OutboxItem(
        id: (j['id'] ?? '') as String,
        accountId: (j['accountId'] ?? '') as String,
        subject: (j['subject'] ?? '') as String,
        to: (j['to'] ?? '') as String,
        createdAt: DateTime.tryParse((j['createdAt'] ?? '') as String) ?? DateTime.now(),
        attempts: (j['attempts'] ?? 0) as int,
        lastError: (j['lastError'] ?? '') as String,
        size: (j['size'] ?? 0) as int,
        path: (j['path'] ?? '') as String,
        sendAfter: DateTime.tryParse((j['sendAfter'] ?? '') as String),
      );
}

class OutboxStore {
  static String get sep => Platform.pathSeparator;

  static List<MailAddress> _parse(String raw) => raw
      .split(RegExp(r'[,;]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .map((e) => MailAddress('', e))
      .toList();

  static Future<Directory> root() async {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}${sep}outbox');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<List<OutboxItem>> load() async {
    final r = await root();
    final out = <OutboxItem>[];
    await for (final e in r.list(followLinks: false)) {
      if (e is Directory) {
        final meta = File('${e.path}${sep}meta.json');
        if (await meta.exists()) {
          try {
            out.add(OutboxItem.fromJson(
                Map<String, dynamic>.from(jsonDecode(await meta.readAsString()) as Map)));
          } catch (_) {}
        }
      }
    }
    out.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return out;
  }

  static Future<void> _writeMeta(OutboxItem item) async {
    final dir = File(item.path).parent;
    await File('${dir.path}${sep}meta.json').writeAsString(jsonEncode(item.toJson()), flush: true);
  }

  static Future<OutboxItem> add({
    required String accountId,
    required MailAddress from,
    required String to,
    String cc = '',
    String bcc = '',
    required String subject,
    required String body,
    List<OutgoingAttachment> attachments = const [],
    String? inReplyTo,
    DateTime? sendAfter,
  }) async {
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    final r = await root();
    final dir = Directory('${r.path}$sep$id');
    await dir.create(recursive: true);
    final msg = await MimeComposer.build(
      from: from,
      to: _parse(to),
      cc: _parse(cc),
      bcc: _parse(bcc),
      subject: subject,
      body: body,
      files: attachments,
      inReplyTo: inReplyTo,
    );
    final f = File('${dir.path}${sep}message.eml');
    await f.writeAsString(msg.renderMessage(), flush: true);
    final item = OutboxItem(
      id: id,
      accountId: accountId,
      subject: subject,
      to: to,
      createdAt: DateTime.now(),
      attempts: 0,
      lastError: '',
      size: await f.length(),
      path: f.path,
      sendAfter: sendAfter,
    );
    await _writeMeta(item);
    return item;
  }

  static Future<void> update(OutboxItem item) => _writeMeta(item);

  static Future<void> remove(String id) async {
    final r = await root();
    final d = Directory('${r.path}$sep$id');
    if (await d.exists()) await d.delete(recursive: true);
  }
}
