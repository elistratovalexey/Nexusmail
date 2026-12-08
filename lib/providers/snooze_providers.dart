import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/snooze_store.dart';

class SnoozeNotifier extends StateNotifier<List<SnoozeEntry>> {
  SnoozeNotifier() : super(const []) { reload(); }

  Future<void> reload() async {
    final l = await SnoozeStore.load();
    if (mounted) state = l;
  }

  Future<void> add(SnoozeEntry e) async {
    final next = [...state.where((x) => x.key != e.key), e];
    state = next;
    await SnoozeStore.save(next);
  }

  Future<void> remove(String key) async {
    final next = state.where((x) => x.key != key).toList();
    state = next;
    await SnoozeStore.save(next);
  }

  Future<List<SnoozeEntry>> collectDue() async {
    final now = DateTime.now();
    final due = state.where((e) => !e.until.isAfter(now)).toList();
    if (due.isEmpty) return const [];
    final next = state.where((e) => e.until.isAfter(now)).toList();
    state = next;
    await SnoozeStore.save(next);
    return due;
  }
}

final snoozeProvider = StateNotifierProvider<SnoozeNotifier, List<SnoozeEntry>>((ref) => SnoozeNotifier());

final snoozedKeysProvider = Provider<Set<String>>((ref) {
  final now = DateTime.now();
  return ref.watch(snoozeProvider).where((e) => e.until.isAfter(now)).map((e) => e.key).toSet();
});

final todayOnlyProvider = StateProvider<bool>((ref) => false);
