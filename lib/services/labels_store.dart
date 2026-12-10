import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class MailLabel {
  final String id;
  final String name;
  final int color;
  const MailLabel({required this.id, required this.name, required this.color});

  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'color': color};
  factory MailLabel.fromJson(Map<String, dynamic> j) => MailLabel(
        id: (j['id'] ?? '') as String,
        name: (j['name'] ?? '') as String,
        color: (j['color'] ?? 0xFF4C6EF5) as int,
      );
}

class LabelsStore {
  static const _defs = 'nexusmail_labels';
  static const _map = 'nexusmail_label_map';

  static List<MailLabel> defaults() => const [
        MailLabel(id: 'work', name: 'Работа', color: 0xFF4C6EF5),
        MailLabel(id: 'personal', name: 'Личное', color: 0xFF0CA678),
        MailLabel(id: 'urgent', name: 'Важное', color: 0xFFE03131),
        MailLabel(id: 'waiting', name: 'Ждёт ответа', color: 0xFFF59F00),
        MailLabel(id: 'later', name: 'Прочитать позже', color: 0xFF7048E8),
      ];

  static Future<List<MailLabel>> loadDefs() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_defs);
    if (raw == null || raw.isEmpty) return defaults();
    try {
      return (jsonDecode(raw) as List)
          .map((e) => MailLabel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return defaults();
    }
  }

  static Future<void> saveDefs(List<MailLabel> l) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_defs, jsonEncode(l.map((e) => e.toJson()).toList()));
  }

  static Future<Map<String, List<String>>> loadMap() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_map);
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw) as Map;
      return m.map((k, v) => MapEntry('$k', ((v as List?) ?? const []).map((e) => '$e').toList()));
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveMap(Map<String, List<String>> m) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_map, jsonEncode(m));
  }
}
