import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/calendar_event.dart';
import '../services/app_log.dart';
import '../services/caldav_service.dart';
import '../services/caldav_store.dart';
import '../services/calendar_store.dart';
import 'calendar_providers.dart';
import 'mail_providers.dart';

class SourcesNotifier extends StateNotifier<List<CalDavSource>> {
  SourcesNotifier() : super(const []) { reload(); }

  Future<void> reload() async {
    final l = await CalDavStore.load();
    if (mounted) state = l;
  }

  Future<void> upsert(CalDavSource s) async {
    final i = state.indexWhere((e) => e.id == s.id);
    final next = i >= 0 ? [...state.sublist(0, i), s, ...state.sublist(i + 1)] : [...state, s];
    state = next;
    await CalDavStore.save(next);
  }

  Future<void> remove(String id) async {
    final next = state.where((e) => e.id != id).toList();
    state = next;
    await CalDavStore.save(next);
  }
}

final caldavSourcesProvider =
    StateNotifierProvider<SourcesNotifier, List<CalDavSource>>((ref) => SourcesNotifier());
final caldavAutoProvider = StateProvider<bool>((ref) => true);
final caldavBusyProvider = StateProvider<bool>((ref) => false);
final caldavStatusProvider = StateProvider<String>((ref) => '');

class CalDavSync {
  /// Пароль источника не хранится отдельно — берётся из почтового аккаунта.
  static CalDavConfig configFor(WidgetRef ref, CalDavSource s) {
    var pass = s.password;
    if (pass.isEmpty) {
      for (final a in ref.read(accountsProvider)) {
        if (a.id == s.accountId) {
          pass = a.password;
          break;
        }
      }
    }
    return CalDavConfig(url: s.url, user: s.user, password: pass);
  }

  static const _palette = [0xFF7048E8, 0xFF1098AD, 0xFF66A80F, 0xFFE03131, 0xFF4C6EF5, 0xFFD6336C];

  static Future<int> syncSource(WidgetRef ref, CalDavSource s) async {
    if (!s.enabled) return 0;
    ref.read(caldavStatusProvider.notifier).state = 'Подключение к ${s.label}…';
    final cfg = configFor(ref, s);
    final cals = await CalDavService.discover(cfg);
    final map = <String, String>{};
    var total = 0;
    for (var i = 0; i < cals.length; i++) {
      final cal = cals[i];
      final id = CalDavStore.bookId(s.id, cal.href);
      map[cal.href] = id;
      await ref.read(calBooksProvider.notifier).upsert(CalBook(
            id: id,
            name: '${cal.name} · ${s.label}',
            color: _palette[i % _palette.length],
            source: 'caldav',
          ));
      ref.read(caldavStatusProvider.notifier).state = 'Чтение «${cal.name}»…';
      final items = await CalDavService.fetchEvents(cfg, cal.href);
      final parsed = <CalEvent>[];
      for (final it in items) {
        parsed.addAll(CalendarStore.importIcs(it.value, id));
      }
      total += ref.read(calEventsProvider.notifier).merge(parsed);
      AppLog.add('caldav', '${s.label} / ${cal.name}: ${parsed.length} событий');
    }
    await ref.read(caldavSourcesProvider.notifier).upsert(
        s.copyWith(lastSync: DateTime.now(), calendars: map));

    // выгрузка локально созданных событий этого источника
    for (final entry in map.entries) {
      for (final e in ref.read(calEventsProvider)) {
        if (e.bookId != entry.value || !e.id.startsWith('ev_')) continue;
        try {
          await CalDavService.putEvent(cfg, entry.key, e.id, CalendarStore.exportIcs([e]));
        } catch (err) {
          AppLog.add('caldav', 'выгрузка ${e.title}: $err');
        }
      }
    }
    ref.read(caldavStatusProvider.notifier).state = 'Обновлено событий: $total';
    return total;
  }

  static Future<int> syncAll(WidgetRef ref) async {
    if (ref.read(caldavBusyProvider)) return 0;
    ref.read(caldavBusyProvider.notifier).state = true;
    var n = 0;
    try {
      for (final s in ref.read(caldavSourcesProvider)) {
        try {
          n += await syncSource(ref, s);
        } catch (e) {
          AppLog.add('caldav', '${s.label}: $e');
          ref.read(caldavStatusProvider.notifier).state = '${s.label}: $e';
        }
      }
    } finally {
      ref.read(caldavBusyProvider.notifier).state = false;
    }
    return n;
  }

  static Future<int> harvestMail(WidgetRef ref) async {
    final added = await MailCalendarHarvest.run(
      ref.read(hubProvider),
      ref.read(accountsProvider),
      (b) => ref.read(calBooksProvider.notifier).upsert(b),
      (e) => ref.read(calEventsProvider.notifier).upsert(e),
    );
    ref.read(caldavStatusProvider.notifier).state = 'Из писем добавлено: $added';
    return added;
  }
}
