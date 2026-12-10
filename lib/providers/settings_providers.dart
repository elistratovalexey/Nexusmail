import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/prefs_service.dart';

class AppSettings {
  final ThemeMode themeMode;
  final ThemeMode readerThemeMode;
  final int pageSize;
  final int pollSeconds;
  final bool newestFirst;
  final bool compact;
  final String signature;
  final String sortField;
  final bool groupByThread;
  final String cloudUrl;
  final String cloudUser;
  final String cloudPassword;
  final bool cloudAuto;
  final bool colorCoding;
  final int accentSeed;
  final bool collectContacts;
  final bool blockRemoteImages;
  final bool purgeCacheOnDelete;
  final bool notifyNewMail;
  final bool renderHtml;
  final String layoutMode;
  final bool trustContactsImages;
  final int sendDelaySeconds;
  final bool notifyVipOnly;
  final bool screenNewSenders;

  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.readerThemeMode = ThemeMode.system,
    this.pageSize = 30,
    this.pollSeconds = 60,
    this.newestFirst = true,
    this.compact = false,
    this.signature = '',
    this.sortField = 'date',
    this.groupByThread = false,
    this.cloudUrl = '',
    this.cloudUser = '',
    this.cloudPassword = '',
    this.cloudAuto = false,
    this.colorCoding = true,
    this.accentSeed = 0xFF2F6BFF,
    this.collectContacts = true,
    this.blockRemoteImages = true,
    this.purgeCacheOnDelete = true,
    this.notifyNewMail = true,
    this.renderHtml = true,
    this.layoutMode = 'wide',
    this.trustContactsImages = true,
    this.sendDelaySeconds = 10,
    this.notifyVipOnly = false,
    this.screenNewSenders = false,
  });

  AppSettings copyWith({
    ThemeMode? themeMode,
    ThemeMode? readerThemeMode,
    int? pageSize,
    int? pollSeconds,
    bool? newestFirst,
    bool? compact,
    String? signature,
    String? sortField,
    bool? groupByThread,
    String? cloudUrl,
    String? cloudUser,
    String? cloudPassword,
    bool? cloudAuto,
    bool? colorCoding,
    int? accentSeed,
    bool? collectContacts,
    bool? blockRemoteImages,
    bool? purgeCacheOnDelete,
    bool? notifyNewMail,
    bool? renderHtml,
    String? layoutMode,
    bool? trustContactsImages,
    int? sendDelaySeconds,
    bool? notifyVipOnly,
    bool? screenNewSenders,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        readerThemeMode: readerThemeMode ?? this.readerThemeMode,
        pageSize: pageSize ?? this.pageSize,
        pollSeconds: pollSeconds ?? this.pollSeconds,
        newestFirst: newestFirst ?? this.newestFirst,
        compact: compact ?? this.compact,
        signature: signature ?? this.signature,
        sortField: sortField ?? this.sortField,
        groupByThread: groupByThread ?? this.groupByThread,
        cloudUrl: cloudUrl ?? this.cloudUrl,
        cloudUser: cloudUser ?? this.cloudUser,
        cloudPassword: cloudPassword ?? this.cloudPassword,
        cloudAuto: cloudAuto ?? this.cloudAuto,
        colorCoding: colorCoding ?? this.colorCoding,
        accentSeed: accentSeed ?? this.accentSeed,
        collectContacts: collectContacts ?? this.collectContacts,
        blockRemoteImages: blockRemoteImages ?? this.blockRemoteImages,
        purgeCacheOnDelete: purgeCacheOnDelete ?? this.purgeCacheOnDelete,
        notifyNewMail: notifyNewMail ?? this.notifyNewMail,
        renderHtml: renderHtml ?? this.renderHtml,
        layoutMode: layoutMode ?? this.layoutMode,
        trustContactsImages: trustContactsImages ?? this.trustContactsImages,
        sendDelaySeconds: sendDelaySeconds ?? this.sendDelaySeconds,
        notifyVipOnly: notifyVipOnly ?? this.notifyVipOnly,
        screenNewSenders: screenNewSenders ?? this.screenNewSenders,
      );

  Map<String, dynamic> toJson() => {
        'theme': themeMode.index,
        'readerTheme': readerThemeMode.index,
        'pageSize': pageSize,
        'poll': pollSeconds,
        'newest': newestFirst,
        'compact': compact,
        'signature': signature,
        'sortField': sortField,
        'thread': groupByThread,
        'cloudUrl': cloudUrl,
        'cloudUser': cloudUser,
        'cloudPassword': cloudPassword,
        'cloudAuto': cloudAuto,
        'colorCoding': colorCoding,
        'accentSeed': accentSeed,
        'collectContacts': collectContacts,
        'blockRemoteImages': blockRemoteImages,
        'purgeCacheOnDelete': purgeCacheOnDelete,
        'notifyNewMail': notifyNewMail,
        'renderHtml': renderHtml,
        'layoutMode': layoutMode,
        'trustContactsImages': trustContactsImages,
        'sendDelaySeconds': sendDelaySeconds,
        'notifyVipOnly': notifyVipOnly,
        'screenNewSenders': screenNewSenders,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    ThemeMode mode(dynamic v, ThemeMode def) {
      final i = (v as int?) ?? def.index;
      return ThemeMode.values[i.clamp(0, ThemeMode.values.length - 1)];
    }

    return AppSettings(
      themeMode: mode(j['theme'], ThemeMode.system),
      readerThemeMode: mode(j['readerTheme'], ThemeMode.system),
      pageSize: (j['pageSize'] as int?) ?? 30,
      pollSeconds: (j['poll'] as int?) ?? 60,
      newestFirst: (j['newest'] as bool?) ?? true,
      compact: (j['compact'] as bool?) ?? false,
      signature: (j['signature'] ?? '') as String,
      sortField: (j['sortField'] ?? 'date') as String,
      groupByThread: (j['thread'] as bool?) ?? false,
      cloudUrl: (j['cloudUrl'] ?? '') as String,
      cloudUser: (j['cloudUser'] ?? '') as String,
      cloudPassword: (j['cloudPassword'] ?? '') as String,
      cloudAuto: (j['cloudAuto'] as bool?) ?? false,
      colorCoding: (j['colorCoding'] as bool?) ?? true,
      accentSeed: (j['accentSeed'] as int?) ?? 0xFF2F6BFF,
      collectContacts: (j['collectContacts'] as bool?) ?? true,
      blockRemoteImages: (j['blockRemoteImages'] as bool?) ?? true,
      purgeCacheOnDelete: (j['purgeCacheOnDelete'] as bool?) ?? true,
      notifyNewMail: (j['notifyNewMail'] as bool?) ?? true,
      renderHtml: (j['renderHtml'] as bool?) ?? true,
      layoutMode: (j['layoutMode'] ?? 'wide') as String,
      trustContactsImages: (j['trustContactsImages'] as bool?) ?? true,
      sendDelaySeconds: (j['sendDelaySeconds'] as int?) ?? 10,
      notifyVipOnly: (j['notifyVipOnly'] as bool?) ?? false,
      screenNewSenders: (j['screenNewSenders'] as bool?) ?? false,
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
