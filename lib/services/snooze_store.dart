import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class SnoozeEntry {
  final String key;
  final int? uid;
  final String account;
  final String folder;
  final String subject;
  final DateTime until;

  const SnoozeEntry({
    required this.key,
    required this.uid,
    required this.account,
    required this.folder,
    required this.subject,
    required this.until,
  });

  Map<String, dynamic> toJson() => {
        'key': key, 'uid': uid, 'account': account,
        'folder': folder, 'subject': subject, 'until': until.toIso8601String(),
      };

  factory SnoozeEntry.fromJson(Map<String, dynamic> j) => SnoozeEntry(
        key: (j['key'] ?? '') as String,
        uid: j['uid'] as int?,
        account: (j['account'] ?? '') as String,
        folder: (j['folder'] ?? '') as String,
        subject: (j['subject'] ?? '') as String,
        until: DateTime.tryParse((j['until'] ?? '') as String) ?? DateTime.now(),
      );
}

class SnoozeStore {
  static const _key = 'nexusmail_snoozed';

  static Future<List<SnoozeEntry>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => SnoozeEntry.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<SnoozeEntry> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(list.map((e) => e.toJson()).toList()));
  }
}
