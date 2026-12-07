import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/mail_rule.dart';

class RulesStore {
  static const _key = 'nexusmail_rules';

  static Future<List<MailRule>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final l = jsonDecode(raw) as List;
      return l.map((e) => MailRule.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<MailRule> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(list.map((e) => e.toJson()).toList()));
  }
}
