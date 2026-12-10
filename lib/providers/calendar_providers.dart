import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/calendar_event.dart';
import '../services/calendar_store.dart';
import '../services/cloud_service.dart';
import '../services/app_log.dart';
import '../services/caldav_store.dart';
import 'caldav_providers.dart';
import 'mail_providers.dart';
import 'settings_providers.dart';

enum CalView { month, week, day, agenda }

class BooksNotifier extends StateNotifier<List<CalBook>> {
  BooksNotifier() : super(CalendarStore.defaultBooks()) { reload(); }

  Future<void> reload() async {
    final b = await CalendarStore.loadBooks();
    if (mounted) state = b;
  }

  Future<void> upsert(CalBook b) async {
    final i = state.indexWhere((e) => e.id == b.id);
    final next = i >= 0 ? [...state.sublist(0, i), b, ...state.sublist(i + 1)] : [...state, b];
    state = next;
    await CalendarStore.saveBooks(next);
  }

  Future<void> remove(String id) async {
    final next = state.where((e) => e.id != id).toList();
    state = next;
    await CalendarStore.saveBooks(next);
  }
}

class EventsNotifier extends StateNotifier<List<CalEvent>> {
  EventsNotifier() : super(const []) { reload(); }

  Future<void> reload() async {
    var list = await CalendarStore.loadEvents();
    if (list.isEmpty && await CalendarStore.needsSeed()) {
      list = CalendarStore.seed();
      await CalendarStore.saveEvents(list);
      await CalendarStore.markSeeded();
    }
    if (mounted) state = list;
  }

  Future<void> upsert(CalEvent e) async {
    final stamped = e.copyWith(updatedAt: DateTime.now());
    final base = stamped.id.contains('@') ? stamped.id.split('@').first : stamped.id;
    final i = state.indexWhere((x) => x.id == base);
    final next = i >= 0
        ? [...state.sublist(0, i), stamped.copyWith(), ...state.sublist(i + 1)]
        : [...state, stamped];
    state = next;
    await CalendarStore.saveEvents(next);
  }

  Future<void> remove(String id) async {
    final base = id.contains('@') ? id.split('@').first : id;
    final next = state.where((e) => e.id != base).toList();
    state = next;
    await CalendarStore.saveEvents(next);
  }

  Future<void> replaceAll(List<CalEvent> list) async {
    state = list;
    await CalendarStore.saveEvents(list);
  }

  int merge(List<CalEvent> incoming) {
    final byId = {for (final e in state) e.id: e};
    var n = 0;
    for (final e in incoming) {
      final old = byId[e.id];
      if (old == null || e.updatedAt.isAfter(old.updatedAt)) {
        byId[e.id] = e;
        n++;
      }
    }
    final next = byId.values.toList();
    state = next;
    CalendarStore.saveEvents(next);
    return n;
  }
}

final calBooksProvider = StateNotifierProvider<BooksNotifier, List<CalBook>>((ref) => BooksNotifier());
final calEventsProvider = StateNotifierProvider<EventsNotifier, List<CalEvent>>((ref) => EventsNotifier());

final calViewProvider = StateProvider<CalView>((ref) => CalView.month);
final calAnchorProvider = StateProvider<DateTime>((ref) => DateTime.now());
final calSelectedProvider = StateProvider<DateTime>((ref) => DateTime.now());
final calSearchProvider = StateProvider<String>((ref) => '');
final calHourHeightProvider = StateProvider<double>((ref) => 52);
final calWeekStartProvider = StateProvider<int>((ref) => 1);
final calShowWeekendsProvider = StateProvider<bool>((ref) => true);
final calShowDeclinedProvider = StateProvider<bool>((ref) => true);
final calWorkStartProvider = StateProvider<double>((ref) => 8);
final calWorkEndProvider = StateProvider<double>((ref) => 20);
final calDefaultReminderProvider = StateProvider<int>((ref) => 10);
final calSyncStateProvider = StateProvider<String>((ref) => '');

DateTime calDayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime calRangeStart(DateTime anchor, CalView view, int weekStart) {
  final d = calDayOnly(anchor);
  switch (view) {
    case CalView.month:
      final first = DateTime(d.year, d.month, 1);
      final shift = (first.weekday - weekStart + 7) % 7;
      return first.subtract(Duration(days: shift));
    case CalView.week:
      final shift = (d.weekday - weekStart + 7) % 7;
      return d.subtract(Duration(days: shift));
    case CalView.day:
      return d;
    case CalView.agenda:
      return d.subtract(const Duration(days: 7));
  }
}

DateTime calRangeEnd(DateTime anchor, CalView view, int weekStart) {
  switch (view) {
    case CalView.month:
      return calRangeStart(anchor, view, weekStart).add(const Duration(days: 42));
    case CalView.week:
      return calRangeStart(anchor, view, weekStart).add(const Duration(days: 7));
    case CalView.day:
      return calDayOnly(anchor).add(const Duration(days: 1));
    case CalView.agenda:
      return calDayOnly(anchor).add(const Duration(days: 60));
  }
}

final calVisibleProvider = Provider<List<CalEvent>>((ref) {
  final books = ref.watch(calBooksProvider);
  final visibleIds = books.where((b) => b.visible).map((b) => b.id).toSet();
  final view = ref.watch(calViewProvider);
  final anchor = ref.watch(calAnchorProvider);
  final weekStart = ref.watch(calWeekStartProvider);
  final weekends = ref.watch(calShowWeekendsProvider);
  final declined = ref.watch(calShowDeclinedProvider);
  final q = ref.watch(calSearchProvider).trim().toLowerCase();
  final from = calRangeStart(anchor, view, weekStart);
  final to = calRangeEnd(anchor, view, weekStart);

  final out = <CalEvent>[];
  for (final e in ref.watch(calEventsProvider)) {
    if (!visibleIds.contains(e.bookId)) {
        continue;
      }
    if (!declined && e.status == 'cancelled') continue;
    for (final o in e.expand(from, to)) {
      if (!weekends && (o.start.weekday == 6 || o.start.weekday == 7)) {
        continue;
      }
      if (q.isNotEmpty &&
          !o.title.toLowerCase().contains(q) &&
          !o.location.toLowerCase().contains(q) &&
          !o.description.toLowerCase().contains(q)) {
        continue;
      }
      out.add(o);
    }
  }
  out.sort((a, b) => a.start.compareTo(b.start));
  return out;
});

final calBookByIdProvider = Provider<Map<String, CalBook>>((ref) {
  return {for (final b in ref.watch(calBooksProvider)) b.id: b};
});

class CalendarCloud {
  static CloudConfig _cfg(WidgetRef ref) {
    final s = ref.read(settingsProvider);
    return CloudConfig(url: s.cloudUrl, user: s.cloudUser, password: s.cloudPassword);
  }

  static Future<void> push(WidgetRef ref) async {
    final s = ref.read(settingsProvider);
    if (!s.cloudAuto || s.cloudUrl.trim().isEmpty) return;
    try {
      final sources = ref.read(caldavSourcesProvider).map((e) {
        final m = e.toJson();
        m.remove('password');
        return m;
      }).toList();
      final prefs = {
        'view': ref.read(calViewProvider).name,
        'weekStart': ref.read(calWeekStartProvider),
        'hourHeight': ref.read(calHourHeightProvider),
        'workStart': ref.read(calWorkStartProvider),
        'workEnd': ref.read(calWorkEndProvider),
        'weekends': ref.read(calShowWeekendsProvider),
        'declined': ref.read(calShowDeclinedProvider),
        'reminder': ref.read(calDefaultReminderProvider),
        'auto': ref.read(caldavAutoProvider),
      };
      await CloudService.putJson(
        _cfg(ref),
        CalendarStore.cloudFile,
        CalendarStore.encodeCloudV2(
          books: ref.read(calBooksProvider),
          events: ref.read(calEventsProvider),
          sources: sources,
          prefs: prefs,
        ),
      );
      ref.read(calSyncStateProvider.notifier).state = 'Календари выгружены в облако';
    } catch (e) {
      AppLog.add('calendar', 'выгрузка: $e');
      ref.read(calSyncStateProvider.notifier).state = 'Ошибка: $e';
    }
  }

  static Future<int> pull(WidgetRef ref) async {
    final s = ref.read(settingsProvider);
    if (s.cloudUrl.trim().isEmpty) return 0;
    try {
      final body = await CloudService.getJson(_cfg(ref), CalendarStore.cloudFile);
      if (body == null) return 0;
      final data = CalendarStore.decodeCloudV2(body);
      for (final b in (data['books'] as List<CalBook>)) {
        if (!ref.read(calBooksProvider).any((x) => x.id == b.id)) {
          await ref.read(calBooksProvider.notifier).upsert(b);
        }
      }
      for (final raw in (data['sources'] as List<Map<String, dynamic>>)) {
        final id = (raw['id'] ?? '') as String;
        if (id.isEmpty || ref.read(caldavSourcesProvider).any((x) => x.id == id)) continue;
        final accId = (raw['accountId'] ?? '') as String;
        var pass = '';
        for (final a in ref.read(accountsProvider)) {
          if (a.id == accId) { pass = a.password; break; }
        }
        await ref.read(caldavSourcesProvider.notifier).upsert(
            CalDavSource.fromJson({...raw, 'password': pass}));
      }
      final prefs = data['prefs'] as Map<String, dynamic>;
      if (prefs.isNotEmpty) {
        ref.read(calWeekStartProvider.notifier).state = (prefs['weekStart'] ?? 1) as int;
        ref.read(calHourHeightProvider.notifier).state = ((prefs['hourHeight'] ?? 52) as num).toDouble();
        ref.read(calWorkStartProvider.notifier).state = ((prefs['workStart'] ?? 8) as num).toDouble();
        ref.read(calWorkEndProvider.notifier).state = ((prefs['workEnd'] ?? 20) as num).toDouble();
        ref.read(calShowWeekendsProvider.notifier).state = (prefs['weekends'] ?? true) as bool;
        ref.read(calShowDeclinedProvider.notifier).state = (prefs['declined'] ?? true) as bool;
        ref.read(calDefaultReminderProvider.notifier).state = (prefs['reminder'] ?? 10) as int;
        ref.read(caldavAutoProvider.notifier).state = (prefs['auto'] ?? true) as bool;
        final v = CalView.values.firstWhere((e) => e.name == (prefs['view'] ?? 'month'),
            orElse: () => CalView.month);
        ref.read(calViewProvider.notifier).state = v;
      }
      final n = ref.read(calEventsProvider.notifier).merge(data['events'] as List<CalEvent>);
      ref.read(calSyncStateProvider.notifier).state = 'Из облака: $n событий';
      return n;
    } catch (e) {
      AppLog.add('calendar', 'загрузка: $e');
      ref.read(calSyncStateProvider.notifier).state = 'Ошибка: $e';
      return 0;
    }
  }
}
