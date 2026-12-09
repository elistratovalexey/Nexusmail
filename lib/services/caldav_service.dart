import 'dart:convert';
import 'package:http/http.dart' as http;

class CalDavConfig {
  final String url;
  final String user;
  final String password;
  const CalDavConfig({required this.url, required this.user, required this.password});
  bool get ok => url.trim().isNotEmpty && user.trim().isNotEmpty;
}

class CalDavCalendar {
  final String href;
  final String name;
  const CalDavCalendar({required this.href, required this.name});
}

class CalDavService {
  static const _dav = 'DAV:';
  static const _cal = 'urn:ietf:params:xml:ns:caldav';

  static String presetFor(String email) {
    final d = email.split('@').last.toLowerCase();
    if (d.contains('yandex') || d.contains('ya.ru')) return 'https://caldav.yandex.ru/';
    if (d.contains('mail.ru') || d.contains('bk.ru') || d.contains('inbox.ru') || d.contains('list.ru')) {
      return 'https://caldav.mail.ru/';
    }
    if (d.contains('rambler')) return 'https://caldav.rambler.ru/';
    if (d.contains('icloud')) return 'https://caldav.icloud.com/';
    return '';
  }

  static Map<String, String> _h(CalDavConfig c, {String? depth, String type = 'application/xml; charset=utf-8'}) {
    final token = base64.encode(utf8.encode('${c.user}:${c.password}'));
    return {
      'Authorization': 'Basic $token',
      'Content-Type': type,
      'Accept': 'application/xml, text/calendar, */*',
      'User-Agent': 'NexusMail-CalDAV',
      if (depth != null) 'Depth': depth,
    };
  }

  static Uri _abs(Uri base, String href) {
    if (href.startsWith('http')) return Uri.parse(href);
    return base.replace(path: href, query: null, fragment: null);
  }

  static String _unescape(String s) => s
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&#13;', '\r')
      .replaceAll('&#10;', '\n')
      .replaceAll('&amp;', '&');

  static List<String> _responses(String xml) {
    final out = <String>[];
    final re = RegExp(r'<(?:\w+:)?response\b[\s\S]*?</(?:\w+:)?response>', caseSensitive: false);
    for (final m in re.allMatches(xml)) {
      out.add(m.group(0)!);
    }
    return out;
  }

  static String? _tag(String xml, String tag) {
    final m = RegExp('<(?:\\w+:)?$tag\\b[^>]*>([\\s\\S]*?)</(?:\\w+:)?$tag>', caseSensitive: false)
        .firstMatch(xml);
    return m?.group(1)?.trim();
  }

  static Future<String> _send(String method, Uri uri, CalDavConfig c,
      {String? depth, String? body}) async {
    final req = http.Request(method, uri)
      ..headers.addAll(_h(c, depth: depth))
      ..body = body ?? '';
    final res = await http.Response.fromStream(await req.send()).timeout(const Duration(seconds: 40));
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw Exception('Сервер отклонил доступ (${res.statusCode}). Нужен пароль приложения.');
    }
    if (res.statusCode >= 400 && res.statusCode != 404) {
      throw Exception('CalDAV ответил ${res.statusCode}');
    }
    return res.body;
  }

  static const _propfindCalendars =
      '<?xml version="1.0" encoding="utf-8"?>'
      '<D:propfind xmlns:D="$_dav" xmlns:C="$_cal">'
      '<D:prop><D:resourcetype/><D:displayname/><D:current-user-principal/><C:calendar-home-set/></D:prop>'
      '</D:propfind>';

  /// Полное обнаружение: principal → calendar-home-set → список календарей.
  static Future<List<CalDavCalendar>> discover(CalDavConfig c) async {
    if (!c.ok) throw Exception('Не заданы адрес или логин CalDAV');
    var base = Uri.parse(c.url.trim());
    if (!base.path.endsWith('/')) base = base.replace(path: '${base.path}/');

    var xml = await _send('PROPFIND', base, c, depth: '1', body: _propfindCalendars);
    var found = _calendarsFrom(xml, base);
    if (found.isNotEmpty) return found;

    final principal = _tag(xml, 'current-user-principal');
    final phref = principal == null ? null : _tag(principal, 'href');
    if (phref != null && phref.isNotEmpty) {
      final pUri = _abs(base, _unescape(phref));
      final pXml = await _send('PROPFIND', pUri, c, depth: '0', body: _propfindCalendars);
      final home = _tag(pXml, 'calendar-home-set');
      final hHref = home == null ? null : _tag(home, 'href');
      if (hHref != null && hHref.isNotEmpty) {
        final hUri = _abs(base, _unescape(hHref));
        xml = await _send('PROPFIND', hUri, c, depth: '1', body: _propfindCalendars);
        found = _calendarsFrom(xml, base);
      }
    }
    if (found.isEmpty) {
      throw Exception('Календари не найдены. Проверьте адрес CalDAV и пароль приложения.');
    }
    return found;
  }

  static List<CalDavCalendar> _calendarsFrom(String xml, Uri base) {
    final out = <CalDavCalendar>[];
    for (final r in _responses(xml)) {
      final type = _tag(r, 'resourcetype') ?? '';
      if (!RegExp(r'<(?:\w+:)?calendar\s*/?>', caseSensitive: false).hasMatch(type)) continue;
      final href = _tag(r, 'href');
      if (href == null || href.isEmpty) continue;
      final name = _tag(r, 'displayname');
      final abs = _abs(base, _unescape(href)).toString();
      out.add(CalDavCalendar(href: abs, name: (name == null || name.isEmpty) ? 'Календарь' : _unescape(name)));
    }
    return out;
  }

  static const _query =
      '<?xml version="1.0" encoding="utf-8"?>'
      '<C:calendar-query xmlns:D="$_dav" xmlns:C="$_cal">'
      '<D:prop><D:getetag/><C:calendar-data/></D:prop>'
      '<C:filter><C:comp-filter name="VCALENDAR"><C:comp-filter name="VEVENT"/></C:comp-filter></C:filter>'
      '</C:calendar-query>';

  /// Возвращает пары (href события, текст ICS).
  static Future<List<MapEntry<String, String>>> fetchEvents(CalDavConfig c, String calendarHref) async {
    final xml = await _send('REPORT', Uri.parse(calendarHref), c, depth: '1', body: _query);
    final out = <MapEntry<String, String>>[];
    for (final r in _responses(xml)) {
      final data = _tag(r, 'calendar-data');
      final href = _tag(r, 'href');
      if (data == null || href == null) continue;
      out.add(MapEntry(_abs(Uri.parse(calendarHref), _unescape(href)).toString(), _unescape(data)));
    }
    return out;
  }

  static Future<void> putEvent(CalDavConfig c, String calendarHref, String uid, String ics) async {
    final base = calendarHref.endsWith('/') ? calendarHref : '$calendarHref/';
    final uri = Uri.parse('$base$uid.ics');
    final res = await http
        .put(uri, headers: _h(c, type: 'text/calendar; charset=utf-8'), body: ics)
        .timeout(const Duration(seconds: 40));
    if (res.statusCode >= 400) throw Exception('Выгрузка события: ${res.statusCode}');
  }

  static Future<void> deleteEvent(CalDavConfig c, String eventHref) async {
    final res = await http
        .delete(Uri.parse(eventHref), headers: _h(c))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode >= 400 && res.statusCode != 404) {
      throw Exception('Удаление события: ${res.statusCode}');
    }
  }
}
