import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_log.dart';

class DesktopIntegration {
  static const appId = 'com.nexusmail.nexusmail';
  static const _flag = 'nexusmail_desktop_path';

  static const _svg = '''<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
<stop offset="0" stop-color="#2F6BFF"/><stop offset="1" stop-color="#00C2D1"/></linearGradient></defs>
<rect x="8" y="8" width="240" height="240" rx="54" fill="url(#g)"/>
<rect x="48" y="76" width="160" height="108" rx="16" fill="#FFFFFF"/>
<path d="M52 88 L128 146 L204 88" fill="none" stroke="#2F6BFF" stroke-width="12" stroke-linecap="round" stroke-linejoin="round"/>
<circle cx="196" cy="76" r="22" fill="#FFA436" stroke="#FFFFFF" stroke-width="6"/></svg>''';

  static String get _home => Platform.environment['HOME'] ?? '';
  static File get _desktop => File('$_home/.local/share/applications/$appId.desktop');
  static File get _icon => File('$_home/.local/share/icons/hicolor/scalable/apps/nexusmail.svg');
  static File get _autostart => File('$_home/.config/autostart/$appId.desktop');

  static bool get supported => Platform.isLinux && _home.isNotEmpty;

  static Future<bool> isInstalled() async {
    if (!supported) return false;
    if (!await _desktop.exists()) return false;
    final body = await _desktop.readAsString();
    return body.contains(Platform.resolvedExecutable);
  }

  static Future<void> install() async {
    if (!supported) return;
    await _icon.parent.create(recursive: true);
    await _icon.writeAsString(_svg, flush: true);
    await _desktop.parent.create(recursive: true);
    final exe = Platform.resolvedExecutable;
    await _desktop.writeAsString('''[Desktop Entry]
Type=Application
Version=1.0
Name=NexusMail
Name[ru]=NexusMail
GenericName=Mail Client
GenericName[ru]=Почтовый клиент
Comment=Mail, calendar and contacts
Comment[ru]=Почта, календарь и контакты
Exec=$exe %u
Icon=${_icon.path}
Terminal=false
Categories=Network;Email;Office;Calendar;
Keywords=mail;email;calendar;почта;письма;календарь;
StartupNotify=true
StartupWMClass=$appId
MimeType=x-scheme-handler/mailto;text/calendar;text/vcard;
Actions=Compose;Calendar;Search;

[Desktop Action Compose]
Name=New message
Name[ru]=Написать письмо
Exec=$exe --compose

[Desktop Action Calendar]
Name=Calendar
Name[ru]=Календарь
Exec=$exe --calendar

[Desktop Action Search]
Name=Search mail
Name[ru]=Поиск по письмам
Exec=$exe --search
''', flush: true);
    await _run('update-desktop-database', ['$_home/.local/share/applications']);
    await _run('gtk-update-icon-cache', ['-f', '-t', '$_home/.local/share/icons/hicolor']);
    await _run('xdg-mime', ['default', '$appId.desktop', 'x-scheme-handler/mailto']);
    final p = await SharedPreferences.getInstance();
    await p.setString(_flag, exe);
    AppLog.add('desktop', 'Запись приложения установлена: ${_desktop.path}');
  }

  /// Ставит запись при первом запуске и обновляет её после переноса сборки.
  static Future<void> ensureInstalled() async {
    if (!supported) return;
    try {
      final p = await SharedPreferences.getInstance();
      final saved = p.getString(_flag) ?? '';
      if (saved != Platform.resolvedExecutable || !await _desktop.exists()) {
        await install();
      }
    } catch (e) {
      AppLog.add('desktop', 'установка записи: $e');
    }
  }

  static Future<void> uninstall() async {
    if (!supported) return;
    if (await _desktop.exists()) await _desktop.delete();
    if (await _autostart.exists()) await _autostart.delete();
    await setPinned(false);
    await _run('update-desktop-database', ['$_home/.local/share/applications']);
    final p = await SharedPreferences.getInstance();
    await p.remove(_flag);
  }

  static Future<List<String>> _favorites() async {
    final r = await Process.run('gsettings', ['get', 'org.gnome.shell', 'favorite-apps']);
    if (r.exitCode != 0) return [];
    return RegExp(r"'([^']+)'|\"([^\"]+)\"")
        .allMatches('${r.stdout}')
        .map((m) => m.group(1) ?? m.group(2) ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
  }

  static Future<bool> isPinned() async {
    if (!supported) return false;
    try {
      return (await _favorites()).contains('$appId.desktop');
    } catch (_) {
      return false;
    }
  }

  static Future<void> setPinned(bool on) async {
    if (!supported) return;
    try {
      final list = await _favorites();
      final id = '$appId.desktop';
      if (on) {
        if (!list.contains(id)) list.add(id);
      } else {
        list.remove(id);
      }
      final value = '[${list.map((e) => "'$e'").join(', ')}]';
      await Process.run('gsettings', ['set', 'org.gnome.shell', 'favorite-apps', value]);
      AppLog.add('desktop', on ? 'Закреплено в доке' : 'Убрано из дока');
    } catch (e) {
      AppLog.add('desktop', 'док: $e');
    }
  }

  static Future<bool> autostartEnabled() async => supported && await _autostart.exists();

  static Future<void> setAutostart(bool on) async {
    if (!supported) return;
    if (on) {
      await install();
      await _autostart.parent.create(recursive: true);
      await _autostart.writeAsString(
        (await _desktop.readAsString()).replaceAll(' %u', ''),
        flush: true,
      );
    } else if (await _autostart.exists()) {
      await _autostart.delete();
    }
  }

  static Future<void> _run(String cmd, List<String> args) async {
    try {
      await Process.run(cmd, args).timeout(const Duration(seconds: 15));
    } catch (_) {}
  }
}
