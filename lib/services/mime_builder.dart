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
    String signatureText = '',
    String signatureImagePath = '',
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

    final plainBody = signatureText.isEmpty ? body : '$body\n\n-- \n$signatureText';
    final hasImage = signatureImagePath.isNotEmpty && File(signatureImagePath).existsSync();

    String textPart(String boundary) {
      final t = StringBuffer();
      void tw([String x = '']) => t.write('$x\r\n');
      tw('--$boundary');
      tw('Content-Type: text/plain; charset=utf-8');
      tw('Content-Transfer-Encoding: base64');
      tw();
      t.write(wrap(base64.encode(utf8.encode(plainBody))));
      return t.toString();
    }

    final altBoundary = 'ALT-${DateTime.now().microsecondsSinceEpoch}';
    final relBoundary = 'REL-${DateTime.now().microsecondsSinceEpoch}';
    String bodyBlock;

    if (!hasImage) {
      bodyBlock = 'Content-Type: text/plain; charset=utf-8\r\n'
          'Content-Transfer-Encoding: base64\r\n\r\n'
          '${wrap(base64.encode(utf8.encode(plainBody)))}';
    } else {
      final esc = body.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
      final sigEsc = signatureText.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
      final html = '<div style="font-family:sans-serif;font-size:14px;white-space:pre-wrap">$esc</div>'
          '<br><div style="font-family:sans-serif;font-size:13px;color:#555">$sigEsc</div>'
          '<br><img src="cid:nexus-signature" alt="signature">';
      final inner = StringBuffer();
      void iw([String x = '']) => inner.write('$x\r\n');
      iw('Content-Type: multipart/related; boundary="$relBoundary"');
      iw();
      iw('--$relBoundary');
      iw('Content-Type: multipart/alternative; boundary="$altBoundary"');
      iw();
      inner.write(textPart(altBoundary));
      iw('--$altBoundary');
      iw('Content-Type: text/html; charset=utf-8');
      iw('Content-Transfer-Encoding: base64');
      iw();
      inner.write(wrap(base64.encode(utf8.encode(html))));
      iw('--$altBoundary--');
      final imgBytes = File(signatureImagePath).readAsBytesSync();
      final ext = signatureImagePath.toLowerCase().split('.').last;
      iw('--$relBoundary');
      iw('Content-Type: ${mimeFor('sig.$ext')}; name="signature.$ext"');
      iw('Content-ID: <nexus-signature>');
      iw('Content-Disposition: inline; filename="signature.$ext"');
      iw('Content-Transfer-Encoding: base64');
      iw();
      inner.write(wrap(base64.encode(imgBytes)));
      iw('--$relBoundary--');
      bodyBlock = inner.toString();
    }

    if (files.isEmpty) {
      b.write(bodyBlock);
    } else {
      final parts = bodyBlock.split('\r\n\r\n');
      final headers = parts.first;
      final content = bodyBlock.substring(headers.length + 4);
      w('Content-Type: multipart/mixed; boundary="$boundary"');
      w();
      w('--$boundary');
      w(headers);
      w();
      b.write(content);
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
