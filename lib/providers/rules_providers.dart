import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/mail_rule.dart';
import '../services/rules_store.dart';

class RulesNotifier extends StateNotifier<List<MailRule>> {
  RulesNotifier() : super(const []) {
    reload();
  }

  Future<void> reload() async {
    final l = await RulesStore.load();
    if (mounted) state = l;
  }

  Future<void> upsert(MailRule r) async {
    final i = state.indexWhere((e) => e.id == r.id);
    final next = i >= 0 ? [...state.sublist(0, i), r, ...state.sublist(i + 1)] : [...state, r];
    state = next;
    await RulesStore.save(next);
  }

  Future<void> remove(String id) async {
    final next = state.where((e) => e.id != id).toList();
    state = next;
    await RulesStore.save(next);
  }

  Future<void> move(int index, int delta) async {
    final j = index + delta;
    if (index < 0 || index >= state.length || j < 0 || j >= state.length) return;
    final next = [...state];
    final item = next.removeAt(index);
    next.insert(j, item);
    state = next;
    await RulesStore.save(next);
  }
}

final rulesProvider = StateNotifierProvider<RulesNotifier, List<MailRule>>((ref) => RulesNotifier());
