import 'dart:convert';
import 'dart:io';
import 'package:enough_mail/enough_mail.dart';
import 'package:path_provider/path_provider.dart';

class StoredAttachment {
  final String fetchId;
  final String fileName;
  final int? size;
  final String path;

  const StoredAttachment({
    required this.fetchId,
    required this.fileName,
    required this.size,
    required this.path,
  });

  bool get exists => path.isNotEmpty && File(path).existsSync();

  Map<String, dynamic> toJson() => {
        'fetchId': fetchId,
        'fileName': fileName,
        'size': size,
        'path': path,
      };

  factory StoredAttachment.fromJson(Map<String, dynamic> j) => StoredAttachment(
        fetchId: (j['fetchId'] ?? '') as String,
        fileName: (j['fileName'] ?? 'attachment') as String,
        size: j['size'] as int?,
        path: (j['path'] ?? '') as String,
      );
}

class StoredMessage {
  final String id;
  final String subject;
  final String fromName;
  final String fromEmail;
  final String date;
  final String? html;
  final String plain;
  final List<StoredAttachment> attachments;
  final DateTime savedAt;

  const StoredMessage({
    required this.id,
    required this.subject,
    required this.fromName,
    required this.fromEmail,
    required this.date,
    required this.html,
    required this.plain,
    required this.attachments,
    required this.savedAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'subject': subject,
        'fromName': fromName,
        'fromEmail': fromEmail,
        'date': date,
        'html': html,
        'plain': plain,
        'attachments': attachments.map((a) => a.toJson()).toList(),
        'savedAt': savedAt.toIso8601String(),
      };

  factory StoredMessage.fromJson(Map<String, dynamic> j) => StoredMessage(
        id: (j['id'] ?? '') as String,
        subject: (j['subject'] ?? 'Без темы') as String,
        fromName: (j['fromName'] ?? '') as String,
        fromEmail: (j['fromEmail'] ?? '') as String,
        date: (j['date'] ?? '') as String,
        html: j['html'] as String?,
        plain: (j['plain'] ?? '') as String,
        attachments: ((j['attachments'] as List?) ?? const [])
            .map((e) => StoredAttachment.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        savedAt: DateTime.tryParse((j['savedAt'] ?? '') as String) ?? DateTime.now(),
      );
}

class MessageStore {
  static String get sep => Platform.pathSeparator;

  static String safe(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  static String msgId(MimeMessage m) => '${m.uid ?? m.sequenceId ?? m.hashCode}';

  static Future<Directory> root() async {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}${sep}mailcache');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<Directory> dirFor(String account, String? folder, String id) async {
    final r = await root();
    final d = Directory(
        '${r.path}$sep${safe(account)}$sep${safe(folder ?? 'INBOX')}$sep${safe(id)}');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<StoredMessage?> load(String account, String? folder, String id) async {
    try {
      final d = await dirFor(account, folder, id);
      final f = File('${d.path}${sep}body.json');
      if (!await f.exists()) return null;
      final j = jsonDecode(await f.readAsString());
      return StoredMessage.fromJson(Map<String, dynamic>.from(j as Map));
    } catch (_) {
      return null;
    }
  }

  static Future<StoredMessage> save(String account, String? folder, MimeMessage msg) async {
    final id = msgId(msg);
    final d = await dirFor(account, folder, id);
    final attDir = Directory('${d.path}${sep}attachments');
    if (!await attDir.exists()) await attDir.create(recursive: true);

    final atts = <StoredAttachment>[];
    for (final info in msg.findContentInfo(disposition: ContentDisposition.attachment)) {
      final name = safe(info.fileName ?? 'attachment_${info.fetchId}');
      try {
        final part = msg.getPart(info.fetchId);
        final bytes = part?.decodeContentBinary();
        if (bytes == null) {
          atts.add(StoredAttachment(
              fetchId: info.fetchId, fileName: info.fileName ?? name, size: info.size, path: ''));
          continue;
        }
        final file = File('${attDir.path}$sep$name');
        if (!await file.exists()) await file.writeAsBytes(bytes, flush: true);
        atts.add(StoredAttachment(
          fetchId: info.fetchId,
          fileName: info.fileName ?? name,
          size: info.size ?? bytes.length,
          path: file.path,
        ));
      } catch (_) {
        atts.add(StoredAttachment(
            fetchId: info.fetchId, fileName: info.fileName ?? name, size: info.size, path: ''));
      }
    }

    final fl = msg.from ?? msg.envelope?.from;
    final from = (fl != null && fl.isNotEmpty) ? fl.first : null;
    final dt = msg.decodeDate();
    final dateText = dt != null
        ? (dt.toString().length >= 16 ? dt.toString().substring(0, 16) : dt.toString())
        : (msg.envelope?.date?.toString() ?? '');

    final stored = StoredMessage(
      id: id,
      subject: msg.decodeSubject() ?? msg.envelope?.subject ?? 'Без темы',
      fromName: from?.personalName ?? '',
      fromEmail: from?.email ?? '',
      date: dateText,
      html: msg.decodeTextHtmlPart(),
      plain: msg.decodeTextPlainPart() ?? '',
      attachments: atts,
      savedAt: DateTime.now(),
    );
    await File('${d.path}${sep}body.json').writeAsString(jsonEncode(stored.toJson()), flush: true);
    return stored;
  }


  static Future<void> remove(String account, String? folder, String id) async {
    try {
      final r = await root();
      final d = Directory('${r.path}$sep${safe(account)}$sep${safe(folder ?? 'INBOX')}$sep${safe(id)}');
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }

  static Future<Map<String, int>> stats() async {
    final r = await root();
    var bytes = 0;
    var count = 0;
    await for (final e in r.list(recursive: true, followLinks: false)) {
      if (e is File) {
        try {
          bytes += await e.length();
          if (e.path.endsWith('body.json')) count++;
        } catch (_) {}
      }
    }
    return {'count': count, 'bytes': bytes};
  }

  static Future<void> clearAll() async {
    final r = await root();
    if (await r.exists()) await r.delete(recursive: true);
    await r.create(recursive: true);
  }
}
