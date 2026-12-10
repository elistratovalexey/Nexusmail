import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class SenderPolicy {
  final Set<String> vip;
  final Set<String> allowed;
  final Set<String> blocked;
  final Set<String> pending;

  const SenderPolicy({
    this.vip = const {},
    this.allowed = const {},
    this.blocked = const {},
    this.pending = const {},
  });

  SenderPolicy copyWith({Set<String>? vip, Set<String>? allowed, Set<String>? blocked, Set<String>? pending}) =>
      SenderPolicy(
        vip: vip ?? this.vip,
        allowed: allowed ?? this.allowed,
        blocked: blocked ?? this.blocked,
        pending: pending ?? this.pending,
      );

  bool known(String email) {
    final e = email.toLowerCase();
    return vip.contains(e) || allowed.contains(e) || blocked.contains(e);
  }

  Map<String, dynamic> toJson() => {
        'vip': vip.toList(), 'allowed': allowed.toList(),
        'blocked': blocked.toList(), 'pending': pending.toList(),
      };

  factory SenderPolicy.fromJson(Map<String, dynamic> j) {
    Set<String> s(String k) => ((j[k] as List?) ?? const []).map((e) => '$e'.toLowerCase()).toSet();
    return SenderPolicy(vip: s('vip'), allowed: s('allowed'), blocked: s('blocked'), pending: s('pending'));
  }
}

class SenderPolicyStore {
  static const _key = 'nexusmail_sender_policy';
  static Future<SenderPolicy> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null || raw.isEmpty) return const SenderPolicy();
    try {
      return SenderPolicy.fromJson(Map<String, dynamic>.from(jsonDecode(raw) as Map));
    } catch (_) {
      return const SenderPolicy();
    }
  }
  static Future<void> save(SenderPolicy s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(s.toJson()));
  }
}
