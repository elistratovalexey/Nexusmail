import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/calendar_event.dart';

class CalendarStore {
  static const _eventsKey = 'nexusmail_calendar_events';
  static const _booksKey = 'nexusmail_calendar_books';
  static const _seedKey = 'nexusmail_calendar_seeded';
  static const cloudFile = 'nexusmail-calendar.json';

  static Future<List<CalBook>> loadBooks() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_booksKey);
    if (raw == null || raw.isEmpty) return defaultBooks();
    try {
      final l = jsonDecode(raw) as List;
      final out = l.map((e) => CalBook.fromJson(Map<String, dynamic>.from(e as Map))).toList();
      return out.isEmpty ? defaultBooks() : out;
    } catch (_) {
      return defaultBooks();
    }
  }

  static Future<void> saveBooks(List<CalBook> books) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_booksKey, jsonEncode(books.map((e) => e.toJson()).toList()));
  }

  static List<CalBook> defaultBooks() => const [
        CalBook(id: 'personal', name: 'Личный', color: 0xFF4C6EF5),
        CalBook(id: 'work', name: 'Работа', color: 0xFFD6336C),
        CalBook(id: 'mail', name: 'Из почты', color: 0xFFF59F00, source: 'mail'),
        CalBook(id: 'holiday', name: 'Праздники', color: 0xFF0CA678),
      ];

  static Future<List<CalEvent>> loadEvents() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_eventsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final l = jsonDecode(raw) as List;
      return l.map((e) => CalEvent.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> saveEvents(List<CalEvent> events) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_eventsKey, jsonEncode(events.map((e) => e.toJson()).toList()));
  }

  static Future<bool> needsSeed() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_seedKey) != true;
  }

  static Future<void> markSeeded() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_seedKey, true);
  }

  static List<CalEvent> seed() {
    final now = DateTime.now();
    final mon = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    DateTime d(int offset, int h, [int m = 0]) => mon.add(Duration(days: offset, hours: h, minutes: m));
    CalEvent mk(String id, String book, String title, DateTime s, Duration len,
            {String loc = '', String desc = '', CalRepeat rep = CalRepeat.none, int rem = 10, bool allDay = false}) =>
        CalEvent(
          id: id,
          bookId: book,
          title: title,
          start: s,
          end: s.add(len),
          allDay: allDay,
          location: loc,
          description: desc,
          reminderMinutes: rem,
          repeat: rep,
          updatedAt: now,
        );
    return [
      mk('seed-standup', 'work', 'Планёрка команды', d(0, 10), const Duration(minutes: 30),
          loc: 'Переговорная 3', desc: 'Статусы, блокеры, план на день', rep: CalRepeat.weekly),
      mk('seed-review', 'work', 'Ревью релиза NexusMail', d(1, 15), const Duration(hours: 1),
          loc: 'Zoom', desc: 'Проверка сборки и списка изменений'),
      mk('seed-client', 'work', 'Созвон с клиентом', d(2, 12), const Duration(minutes: 45),
          loc: 'Google Meet', desc: 'Обсуждение интеграции почты'),
      mk('seed-deadline', 'work', 'Дедлайн: отчёт по спринту', d(4, 18), const Duration(hours: 1), rem: 60),
      mk('seed-gym', 'personal', 'Тренировка', d(0, 19), const Duration(hours: 1), rep: CalRepeat.weekly, rem: 30),
      mk('seed-dentist', 'personal', 'Стоматолог', d(3, 9, 30), const Duration(minutes: 45),
          loc: 'Клиника на Тверской', rem: 120),
      mk('seed-birthday', 'holiday', 'День рождения Анны', d(5, 0), const Duration(days: 1), allDay: true, rem: 1440),
      mk('seed-payment', 'personal', 'Оплата интернета', d(2, 0), const Duration(days: 1), allDay: true, rem: 720),
      mk('seed-mail-sync', 'mail', 'Проверка почтовых правил', d(1, 11), const Duration(minutes: 20)),
      mk('seed-weekend', 'holiday', 'Выходные', d(5, 0), const Duration(days: 2), allDay: true, rem: -1),
    ];
  }

  // ── ICS ──
  static String _fmt(DateTime d, bool allDay) {
    final u = d.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    final base = '${u.year}${two(u.month)}${two(u.day)}';
    return allDay ? base : '${base}T${two(u.hour)}${two(u.minute)}${two(u.second)}Z';
  }

  static DateTime? _parseDate(String v) {
    final s = v.trim();
    final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$').firstMatch(s);
    if (m == null) return null;
    final y = int.parse(m.group(1)!), mo = int.parse(m.group(2)!), da = int.parse(m.group(3)!);
    final h = int.tryParse(m.group(4) ?? '0') ?? 0;
    final mi = int.tryParse(m.group(5) ?? '0') ?? 0;
    final se = int.tryParse(m.group(6) ?? '0') ?? 0;
    return m.group(7) != null ? DateTime.utc(y, mo, da, h, mi, se).toLocal() : DateTime(y, mo, da, h, mi, se);
  }

  static String exportIcs(List<CalEvent> events, {String name = 'NexusMail'}) {
    final b = StringBuffer();
    void w(String s) => b.write('$s\r\n');
    w('BEGIN:VCALENDAR');
    w('VERSION:2.0');
    w('PRODID:-//NexusMail//Calendar//RU');
    w('CALSCALE:GREGORIAN');
    w('X-WR-CALNAME:$name');
    for (final e in events) {
      w('BEGIN:VEVENT');
      w('UID:${e.id}@nexusmail');
      w('DTSTAMP:${_fmt(DateTime.now(), false)}');
      w(e.allDay ? 'DTSTART;VALUE=DATE:${_fmt(e.start, true)}' : 'DTSTART:${_fmt(e.start, false)}');
      w(e.allDay ? 'DTEND;VALUE=DATE:${_fmt(e.end, true)}' : 'DTEND:${_fmt(e.end, false)}');
      w('SUMMARY:${e.title.replaceAll('\n', ' ')}');
      if (e.location.isNotEmpty) w('LOCATION:${e.location.replaceAll('\n', ' ')}');
      if (e.description.isNotEmpty) w('DESCRIPTION:${e.description.replaceAll('\n', '\\n')}');
      if (e.organizer.isNotEmpty) w('ORGANIZER:mailto:${e.organizer}');
      for (final a in e.attendees) {
        w('ATTENDEE;RSVP=TRUE:mailto:$a');
      }
      w('STATUS:${e.status.toUpperCase()}');
      if (e.repeat != CalRepeat.none) {
        w('RRULE:FREQ=${e.repeat.name.toUpperCase()}');
      }
      if (e.reminderMinutes >= 0) {
        w('BEGIN:VALARM');
        w('ACTION:DISPLAY');
        w('TRIGGER:-PT${e.reminderMinutes}M');
        w('DESCRIPTION:${e.title}');
        w('END:VALARM');
      }
      w('END:VEVENT');
    }
    w('END:VCALENDAR');
    return b.toString();
  }

  static List<CalEvent> importIcs(String text, String bookId) {
    final unfolded = text.replaceAll(RegExp(r'\r?\n[ \t]'), '');
    final out = <CalEvent>[];
    Map<String, String>? cur;
    final attendees = <String>[];
    var alarm = -1;
    for (final raw in unfolded.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      final up = line.toUpperCase();
      if (up == 'BEGIN:VEVENT') {
        cur = {};
        attendees.clear();
        alarm = -1;
        continue;
      }
      if (up == 'END:VEVENT') {
        if (cur != null) {
          final st = _parseDate(cur['DTSTART'] ?? '');
          if (st != null) {
            final en = _parseDate(cur['DTEND'] ?? '') ?? st.add(const Duration(hours: 1));
            final allDay = (cur['DTSTART-VALUE'] ?? '') == 'DATE' || (cur['DTSTART'] ?? '').length == 8;
            final rrule = (cur['RRULE'] ?? '').toUpperCase();
            var rep = CalRepeat.none;
            if (rrule.contains('FREQ=DAILY')) rep = CalRepeat.daily;
            if (rrule.contains('FREQ=WEEKLY')) rep = CalRepeat.weekly;
            if (rrule.contains('FREQ=MONTHLY')) rep = CalRepeat.monthly;
            if (rrule.contains('FREQ=YEARLY')) rep = CalRepeat.yearly;
            out.add(CalEvent(
              id: cur['UID'] ?? 'ics_${DateTime.now().microsecondsSinceEpoch}_${out.length}',
              bookId: bookId,
              title: cur['SUMMARY'] ?? 'Без названия',
              start: st,
              end: en,
              allDay: allDay,
              location: cur['LOCATION'] ?? '',
              description: (cur['DESCRIPTION'] ?? '').replaceAll('\\n', '\n'),
              organizer: (cur['ORGANIZER'] ?? '').replaceFirst(RegExp(r'^mailto:', caseSensitive: false), ''),
              attendees: List.of(attendees),
              status: (cur['STATUS'] ?? 'CONFIRMED').toLowerCase(),
              reminderMinutes: alarm,
              repeat: rep,
              updatedAt: DateTime.now(),
            ));
          }
        }
        cur = null;
        continue;
      }
      if (cur == null) continue;
      final i = line.indexOf(':');
      if (i <= 0) continue;
      final left = line.substring(0, i);
      final value = line.substring(i + 1).trim();
      final parts = left.split(';');
      final key = parts.first.toUpperCase();
      if (key == 'ATTENDEE') {
        attendees.add(value.replaceFirst(RegExp(r'^mailto:', caseSensitive: false), ''));
        continue;
      }
      if (key == 'TRIGGER') {
        final m = RegExp(r'-PT(\d+)M').firstMatch(value);
        if (m != null) alarm = int.parse(m.group(1)!);
        continue;
      }
      if (key == 'DTSTART' && parts.any((p) => p.toUpperCase() == 'VALUE=DATE')) {
        cur['DTSTART-VALUE'] = 'DATE';
      }
      cur.putIfAbsent(key, () => value);
    }
    return out;
  }


  static String encodeCloudV2({
    required List<CalBook> books,
    required List<CalEvent> events,
    required List<Map<String, dynamic>> sources,
    required Map<String, dynamic> prefs,
  }) =>
      jsonEncode({
        'app': 'NexusMail',
        'type': 'calendar',
        'schema': 2,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'books': books.map((e) => e.toJson()).toList(),
        'events': events.map((e) => e.toJson()).toList(),
        'sources': sources,
        'prefs': prefs,
      });

  static Map<String, dynamic> decodeCloudV2(String body) {
    final j = jsonDecode(body) as Map;
    return {
      'books': ((j['books'] as List?) ?? const [])
          .map((e) => CalBook.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      'events': ((j['events'] as List?) ?? const [])
          .map((e) => CalEvent.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      'sources': ((j['sources'] as List?) ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      'prefs': Map<String, dynamic>.from((j['prefs'] as Map?) ?? const {}),
    };
  }

  static String encodeCloud(List<CalBook> books, List<CalEvent> events) => jsonEncode({
        'app': 'NexusMail',
        'type': 'calendar',
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'books': books.map((e) => e.toJson()).toList(),
        'events': events.map((e) => e.toJson()).toList(),
      });

  static Map<String, dynamic> decodeCloud(String body) {
    final j = jsonDecode(body) as Map;
    return {
      'books': ((j['books'] as List?) ?? const [])
          .map((e) => CalBook.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      'events': ((j['events'] as List?) ?? const [])
          .map((e) => CalEvent.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    };
  }
}
