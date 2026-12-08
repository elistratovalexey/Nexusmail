import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class DraftAutosave {
  static const _key = 'nexusmail_compose_autosave';

  static Future<void> save(Map<String, String> data) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode({...data, 'ts': DateTime.now().toIso8601String()}));
  }

  static Future<Map<String, String>?> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final out = m.map((k, v) => MapEntry(k, '$v'));
      if ((out['body'] ?? '').trim().isEmpty && (out['to'] ?? '').trim().isEmpty) return null;
      return out;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(_key);
  }
}
