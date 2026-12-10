import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/sender_policy_store.dart';

class SenderPolicyNotifier extends StateNotifier<SenderPolicy> {
  SenderPolicyNotifier() : super(const SenderPolicy()) { reload(); }

  Future<void> reload() async {
    final s = await SenderPolicyStore.load();
    if (mounted) state = s;
  }

  Future<void> _save(SenderPolicy s) async {
    state = s;
    await SenderPolicyStore.save(s);
  }

  Future<void> vip(String email, bool on) async {
    final e = email.toLowerCase();
    final v = {...state.vip};
    on ? v.add(e) : v.remove(e);
    final a = {...state.allowed}..add(e);
    final p = {...state.pending}..remove(e);
    await _save(state.copyWith(vip: v, allowed: a, pending: p));
  }

  Future<void> allow(String email) async {
    final e = email.toLowerCase();
    await _save(state.copyWith(
      allowed: {...state.allowed}..add(e),
      pending: {...state.pending}..remove(e),
      blocked: {...state.blocked}..remove(e),
    ));
  }

  Future<void> block(String email) async {
    final e = email.toLowerCase();
    await _save(state.copyWith(
      blocked: {...state.blocked}..add(e),
      pending: {...state.pending}..remove(e),
      vip: {...state.vip}..remove(e),
    ));
  }

  Future<void> screen(Iterable<String> emails) async {
    final pending = {...state.pending};
    var changed = false;
    for (final raw in emails) {
      final e = raw.toLowerCase().trim();
      if (e.isEmpty || state.known(e) || pending.contains(e)) continue;
      pending.add(e);
      changed = true;
    }
    if (changed) await _save(state.copyWith(pending: pending));
  }
}

final senderPolicyProvider =
    StateNotifierProvider<SenderPolicyNotifier, SenderPolicy>((ref) => SenderPolicyNotifier());
