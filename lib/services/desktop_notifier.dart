import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';

class DesktopNotifier {
  static const _ch = MethodChannel('nexusmail/notifications');

  static bool get supported =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS || Platform.isAndroid;

  static Future<bool> androidEnabled() async {
    if (!Platform.isAndroid) return true;
    try { return await _ch.invokeMethod<bool>('areEnabled') ?? false; } catch (_) { return false; }
  }

  static Future<void> androidRequest() async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('requestPermission'); } catch (_) {}
  }

  static Future<void> androidSettings() async {
    if (!Platform.isAndroid) return;
    try { await _ch.invokeMethod('openSettings'); } catch (_) {}
  }

  static String _esc(String s) => s.replaceAll('"', "'").replaceAll('\n', ' · ');

  static Future<bool> newMail(int count, String preview) async {
    final title = 'NexusMail: новых писем $count';
    final body = preview.trim().isEmpty ? 'Откройте приложение, чтобы прочитать' : _esc(preview);
    return send(title, body);
  }

  static Future<bool> send(String title, String body) async {
    try {
      if (Platform.isAndroid) {
        return await _ch.invokeMethod<bool>('show', {'title': title, 'body': body}) ?? false;
      }
      if (Platform.isLinux) {
        final r = await Process.run('notify-send', ['-a', 'NexusMail', '-i', 'nexusmail', title, body]);
        return r.exitCode == 0;
      }
      if (Platform.isMacOS) {
        final script = 'display notification "${_esc(body)}" with title "${_esc(title)}"';
        final r = await Process.run('osascript', ['-e', script]);
        return r.exitCode == 0;
      }
      if (Platform.isWindows) {
        final ps = '''
\$ErrorActionPreference = 'Stop'
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom, ContentType = WindowsRuntime] | Out-Null
\$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
\$xml.LoadXml('<toast><visual><binding template="ToastText02"><text id="1">${_esc(title)}</text><text id="2">${_esc(body)}</text></binding></visual></toast>')
\$toast = [Windows.UI.Notifications.ToastNotification]::new(\$xml)
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('NexusMail').Show(\$toast)
''';
        final bytes = <int>[];
        for (final u in ps.codeUnits) {
          bytes.add(u & 0xFF);
          bytes.add((u >> 8) & 0xFF);
        }
        final r = await Process.run('powershell',
            ['-NoProfile', '-NonInteractive', '-EncodedCommand', base64.encode(bytes)]);
        return r.exitCode == 0;
      }
    } catch (_) {}
    return false;
  }
}
