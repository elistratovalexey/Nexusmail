import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/calendar_event.dart';
import 'calendar_store.dart';
import 'caldav_service.dart';

class CalDavSource {
  final String id;
  final String accountId;
  final String label;
  final String url;
  final String user;
  final String password;
  final bool enabled;
  final DateTime? lastSync;
  final Map<String, String> calendars;

  const CalDavSource({
    required this.id,
    required this.accountId,
    required this.label,
    required this.url,
    required this.user,
    required this.password,
    this.enabled = true,
    this.lastSync,
    this.calendars = const {},
  });

  CalDavConfig get config => CalDavConfig(url: url, user: user, password: password);

  CalDavSource copyWith({
    bool? enabled,
    DateTime? lastSync,
    Map<String, String>? calendars,
    String? url,
    String? password,
  }) =>
      CalDavSource(
        id: id,
        accountId: accountId,
        label: label,
        url: url ?? this.url,
        user: user,
        password: password ?? this.password,
        enabled: enabled ?? this.enabled,
        lastSync: lastSync ?? this.lastSync,
        calendars: calendars ?? this.calendars,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'accountId': accountId,
        'label': label,
        'url': url,
        'user': user,
        'password': password,
        'enabled': enabled,
        'lastSync': lastSync?.toIso8601String(),
        'calendars': calendars,
      };

  factory CalDavSource.fromJson(Map<String, dynamic> j) => CalDavSource(
        id: (j['id'] ?? '') as String,
        accountId: (j['accountId'] ?? '') as String,
        label: (j['label'] ?? '') as String,
        url: (j['url'] ?? '') as String,
        user: (j['user'] ?? '') as String,
        password: (j['password'] ?? '') as String,
        enabled: (j['enabled'] ?? true) as bool,
        lastSync: DateTime.tryParse((j['lastSync'] ?? '') as String),
        calendars: Map<String, String>.from((j['calendars'] as Map?) ?? const {}),
      );
}

class CalDavStore {
  static const _key = 'nexusmail_caldav_sources';
  static const autoKey = 'nexusmail_calendar_auto';

  static Future<List<CalDavSource>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => CalDavSource.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> save(List<CalDavSource> list) async {
    final p = await SharedPreferences.getInstance();
    final safe = list.map((e) {
      final m = e.toJson();
      m['password'] = '';
      return m;
    }).toList();
    await p.setString(_key, jsonEncode(safe));
  }

  static Future<bool> autoEnabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(autoKey) ?? true;
  }

  static Future<void> setAuto(bool v) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(autoKey, v);
  }

  static String bookId(String sourceId, String href) =>
      'cd-${sourceId}-${href.hashCode.toRadixString(16)}';
}

/// Собирает приглашения и .ics из писем всех подключённых ящиков.
class MailCalendarHarvest {
  static Future<int> run(dynamic hub, List<dynamic> accounts,
      Future<void> Function(CalBook) upsertBook, Future<void> Function(CalEvent) upsertEvent) async {
    var added = 0;
    for (final a in accounts) {
      final svc = hub.byId(a.id);
      if (svc == null || !svc.isConnected) continue;
      final book = CalBook(
        id: 'mail-${a.id}',
        name: 'Почта: ${a.email}',
        color: 0xFFF59F00,
        source: 'mail',
      );
      await upsertBook(book);
      try {
        final list = await svc.fetchPage(page: 1, pageSize: 40);
        for (final m in list) {
          try {
            final st = await svc.openMessage(m);
            var texts = <String>[];
            if (st.plain.toUpperCase().contains('BEGIN:VCALENDAR')) texts.add(st.plain);
            for (final at in st.attachments) {
              if (!at.fileName.toLowerCase().endsWith('.ics') || !at.exists) continue;
              texts.add(await File(at.path).readAsString());
            }
            for (final t in texts) {
              for (final e in CalendarStore.importIcs(t, book.id)) {
                await upsertEvent(e);
                added++;
              }
            }
          } catch (_) {}
        }
      } catch (_) {}
    }
    return added;
  }
}
