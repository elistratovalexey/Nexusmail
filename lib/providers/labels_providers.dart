import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/labels_store.dart';

class LabelsNotifier extends StateNotifier<List<MailLabel>> {
  LabelsNotifier() : super(LabelsStore.defaults()) { reload(); }
  Future<void> reload() async {
    final l = await LabelsStore.loadDefs();
    if (mounted) state = l;
  }
  Future<void> upsert(MailLabel l) async {
    final i = state.indexWhere((e) => e.id == l.id);
    final next = i >= 0 ? [...state.sublist(0, i), l, ...state.sublist(i + 1)] : [...state, l];
    state = next;
    await LabelsStore.saveDefs(next);
  }
  Future<void> remove(String id) async {
    final next = state.where((e) => e.id != id).toList();
    state = next;
    await LabelsStore.saveDefs(next);
  }
}

class LabelMapNotifier extends StateNotifier<Map<String, List<String>>> {
  LabelMapNotifier() : super(const {}) { reload(); }
  Future<void> reload() async {
    final m = await LabelsStore.loadMap();
    if (mounted) state = m;
  }
  Future<void> toggle(String key, String labelId) async {
    final cur = [...(state[key] ?? const <String>[])];
    cur.contains(labelId) ? cur.remove(labelId) : cur.add(labelId);
    final next = {...state};
    if (cur.isEmpty) {
      next.remove(key);
    } else {
      next[key] = cur;
    }
    state = next;
    await LabelsStore.saveMap(next);
  }
}

final labelsProvider = StateNotifierProvider<LabelsNotifier, List<MailLabel>>((ref) => LabelsNotifier());
final labelMapProvider =
    StateNotifierProvider<LabelMapNotifier, Map<String, List<String>>>((ref) => LabelMapNotifier());
final labelFilterProvider = StateProvider<String?>((ref) => null);
