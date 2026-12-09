import 'package:flutter/foundation.dart';

class LogEntry {
  final DateTime at;
  final String tag;
  final String text;
  const LogEntry(this.at, this.tag, this.text);

  String get line =>
      '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}:'
      '${at.second.toString().padLeft(2, '0')} [$tag] $text';
}

class AppLog {
  static const int max = 300;
  static final ValueNotifier<List<LogEntry>> notifier = ValueNotifier(const []);
  static final List<LogEntry> _items = [];

  static void add(String tag, String text) {
    _items.insert(0, LogEntry(DateTime.now(), tag, text));
    if (_items.length > max) _items.removeRange(max, _items.length);
    notifier.value = List.unmodifiable(_items);
    if (kDebugMode) debugPrint('[$tag] $text');
  }

  static List<LogEntry> get items => List.unmodifiable(_items);

  static void clear() {
    _items.clear();
    notifier.value = const [];
  }

  static String report() => _items.map((e) => e.line).join('\n');
}
