import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/prefs_service.dart';

class AppSettings {
  final ThemeMode themeMode;
  final int pageSize;
  final int pollSeconds;
  final bool newestFirst;
  final bool compact;
  final String signature;
  final String sortField;
  final bool groupByThread;

  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.pageSize = 30,
    this.pollSeconds = 60,
    this.newestFirst = true,
    this.compact = false,
    this.signature = '',
    this.sortField = 'date',
    this.groupByThread = false,
  });

  AppSettings copyWith({
    ThemeMode? themeMode,
    int? pageSize,
    int? pollSeconds,
    bool? newestFirst,
    bool? compact,
    String? signature,
    String? sortField,
    bool? groupByThread,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        pageSize: pageSize ?? this.pageSize,
        pollSeconds: pollSeconds ?? this.pollSeconds,
        newestFirst: newestFirst ?? this.newestFirst,
        compact: compact ?? this.compact,
        signature: signature ?? this.signature,
        sortField: sortField ?? this.sortField,
        groupByThread: groupByThread ?? this.groupByThread,
      );

  Map<String, dynamic> toJson() => {
        'theme': themeMode.index,
        'pageSize': pageSize,
        'poll': pollSeconds,
        'newest': newestFirst,
        'compact': compact,
        'signature': signature,
        'sortField': sortField,
        'thread': groupByThread,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    final t = (j['theme'] as int?) ?? ThemeMode.system.index;
    return AppSettings(
      themeMode: ThemeMode.values[t.clamp(0, ThemeMode.values.length - 1)],
      pageSize: (j['pageSize'] as int?) ?? 30,
      pollSeconds: (j['poll'] as int?) ?? 60,
      newestFirst: (j['newest'] as bool?) ?? true,
      compact: (j['compact'] as bool?) ?? false,
      signature: (j['signature'] ?? '') as String,
      sortField: (j['sortField'] ?? 'date') as String,
      groupByThread: (j['thread'] as bool?) ?? false,
    );
  }
}

class SettingsNotifier extends StateNotifier<AppSettings> {
  SettingsNotifier([AppSettings? initial]) : super(initial ?? const AppSettings());

  void update(AppSettings s) {
    state = s;
    PrefsService.saveSettings(s.toJson());
  }
}

final settingsProvider = StateNotifierProvider<SettingsNotifier, AppSettings>((ref) => SettingsNotifier());
