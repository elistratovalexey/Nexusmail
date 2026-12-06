import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/cached_mail.dart';

class PrefsService {
  static Future<Map<String, dynamic>> loadSettings() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString('nexusmail_settings');
    if (raw == null || raw.isEmpty) return {};
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveSettings(Map<String, dynamic> s) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('nexusmail_settings', jsonEncode(s));
  }

  static String _key(String account, String folder) =>
      'cache_${account}_${folder.isEmpty ? 'INBOX' : folder}';

  static Future<List<CachedMail>> loadCache(String account, String folder) async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key(account, folder));
    if (raw == null || raw.isEmpty) return [];
    try {
      final l = jsonDecode(raw) as List;
      return l.map((e) => CachedMail.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveCache(String account, String folder, List<CachedMail> items) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key(account, folder), jsonEncode(items.map((e) => e.toJson()).toList()));
  }
}
