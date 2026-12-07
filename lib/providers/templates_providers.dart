import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/quick_template.dart';
import '../services/templates_store.dart';

class TemplatesNotifier extends StateNotifier<List<QuickTemplate>> {
  TemplatesNotifier() : super(const []) {
    reload();
  }

  Future<void> reload() async {
    final l = await TemplatesStore.load();
    if (mounted) state = l;
  }

  Future<void> upsert(QuickTemplate t) async {
    final i = state.indexWhere((e) => e.id == t.id);
    final next = i >= 0 ? [...state.sublist(0, i), t, ...state.sublist(i + 1)] : [...state, t];
    state = next;
    await TemplatesStore.save(next);
  }

  Future<void> remove(String id) async {
    final next = state.where((e) => e.id != id).toList();
    state = next;
    await TemplatesStore.save(next);
  }
}

final templatesProvider =
    StateNotifierProvider<TemplatesNotifier, List<QuickTemplate>>((ref) => TemplatesNotifier());
