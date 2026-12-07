import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/quick_template.dart';

class TemplatesStore {
  static const _key = 'nexusmail_templates';

  static Future<List<QuickTemplate>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final l = jsonDecode(raw) as List;
      return l.map((e) => QuickTemplate.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<void> save(List<QuickTemplate> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(list.map((e) => e.toJson()).toList()));
  }
}
