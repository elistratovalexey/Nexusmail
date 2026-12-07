import 'dart:convert';
import 'dart:io';
import 'package:enough_mail/enough_mail.dart';

class OutgoingAttachment {
  final String path;
  final String name;
  final int size;
  const OutgoingAttachment({required this.path, required this.name, required this.size});
}

class MimeComposer {
  static bool _ascii(String s) => s.runes.every((r) => r < 128);

  static String enc(String s) =>
      _ascii(s) ? s : '=?UTF-8?B?${base64.encode(utf8.encode(s))}?=';

  static String addr(MailAddress a) {
    final n = (a.personalName ?? '').trim();
    return n.isEmpty ? a.email : '${enc(n)} <${a.email}>';
  }

  static String list(List<MailAddress> l) => l.map(addr).join(', ');

  static String wrap(String b64) {
    final b = StringBuffer();
    for (var i = 0; i < b64.length; i += 76) {
      final end = (i + 76) > b64.length ? b64.length : i + 76;
      b.write('${b64.substring(i, end)}\r\n');
    }
    return b.toString();
  }

  static String mimeFor(String name) {
    final parts = name.toLowerCase().split('.');
    final e = parts.length > 1 ? parts.last : '';
    const m = <String, String>{
      'pdf': 'application/pdf',
      'png': 'image/png',
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'gif': 'image/gif',
      'webp': 'image/webp',
      'svg': 'image/svg+xml',
      'txt': 'text/plain',
      'csv': 'text/csv',
      'html': 'text/html',
      'zip': 'application/zip',
      'rar': 'application/vnd.rar',
      '7z': 'application/x-7z-compressed',
      'mp3': 'audio/mpeg',
      'wav': 'audio/wav',
      'mp4': 'video/mp4',
      'doc': 'application/msword',
      'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls': 'application/vnd.ms-excel',
      'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt': 'application/vnd.ms-powerpoint',
      'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    };
    return m[e] ?? 'application/octet-stream';
  }

  static Future<MimeMessage> build({
    required MailAddress from,
    required List<MailAddress> to,
    List<MailAddress> cc = const [],
    List<MailAddress> bcc = const [],
    required String subject,
    required String body,
    List<OutgoingAttachment> files = const [],
    String? inReplyTo,
  }) async {
    final boundary = 'NexusMail-${DateTime.now().microsecondsSinceEpoch}';
    final b = StringBuffer();
    void w([String s = '']) => b.write('$s\r\n');

    w('From: ${addr(from)}');
    if (to.isNotEmpty) w('To: ${list(to)}');
    if (cc.isNotEmpty) w('Cc: ${list(cc)}');
    if (bcc.isNotEmpty) w('Bcc: ${list(bcc)}');
    w('Subject: ${enc(subject)}');
    w('Date: ${HttpDate.format(DateTime.now().toUtc())}');
    if (inReplyTo != null && inReplyTo.trim().isNotEmpty) {
      w('In-Reply-To: ${inReplyTo.trim()}');
      w('References: ${inReplyTo.trim()}');
    }
    w('MIME-Version: 1.0');

    if (files.isEmpty) {
      w('Content-Type: text/plain; charset=utf-8');
      w('Content-Transfer-Encoding: base64');
      w();
      b.write(wrap(base64.encode(utf8.encode(body))));
    } else {
      w('Content-Type: multipart/mixed; boundary="$boundary"');
      w();
      w('--$boundary');
      w('Content-Type: text/plain; charset=utf-8');
      w('Content-Transfer-Encoding: base64');
      w();
      b.write(wrap(base64.encode(utf8.encode(body))));
      for (final f in files) {
        final bytes = await File(f.path).readAsBytes();
        w('--$boundary');
        w('Content-Type: ${mimeFor(f.name)}; name="${enc(f.name)}"');
        w('Content-Disposition: attachment; filename="${enc(f.name)}"');
        w('Content-Transfer-Encoding: base64');
        w();
        b.write(wrap(base64.encode(bytes)));
      }
      w('--$boundary--');
    }
    return MimeMessage.parseFromText(b.toString());
  }
}
