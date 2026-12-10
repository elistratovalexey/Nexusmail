import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../services/mail_service.dart';
import '../services/mail_hub.dart';
import '../services/dedupe.dart';
import '../services/storage_service.dart';
import '../services/prefs_service.dart';
import '../services/contacts_store.dart';
import '../services/message_store.dart';
import '../services/mail_dates.dart';
import '../models/account.dart';
import '../models/cached_mail.dart';
import 'settings_providers.dart';
import 'labels_providers.dart';
import 'sender_policy_providers.dart';
import 'progress_providers.dart';
import 'snooze_providers.dart';

String msgKey(MimeMessage m) => '${accountOf(m) ?? '-'}|${m.uid ?? m.sequenceId ?? m.hashCode}';

MailAddress? senderOf(MimeMessage m) {
  final list = m.from ?? m.envelope?.from;
  return (list != null && list.isNotEmpty) ? list.first : null;
}

String subjectOf(MimeMessage m) => m.decodeSubject() ?? m.envelope?.subject ?? 'Без темы';

String dateTextOf(MimeMessage m) {
  final d = dateOf(m);
  if (d != null) return MailDates.full(d);
  final raw = m.envelope?.date;
  if (raw == null) return '';
  return MailDates.fmt(raw.toString());
}

DateTime? dateOf(MimeMessage m) {
  final d = m.decodeDate();
  if (d != null) return d;
  final raw = m.envelope?.date;
  if (raw == null) return null;
  return DateTime.tryParse(raw.toString());
}

final appVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return info.version;
});

final mailServiceProvider = Provider<MailService>((ref) => MailService());
final hubProvider = Provider<MailHub>((ref) => MailHub());
final hubRevisionProvider = StateProvider<int>((ref) => 0);
final unifiedProvider = StateProvider<bool>((ref) => false);

final accountsProvider =
    StateNotifierProvider<AccountsNotifier, List<NexusMailAccount>>((ref) => AccountsNotifier());

final currentAccountProvider = StateProvider<NexusMailAccount?>((ref) => null);
final selectedFolderPathProvider = StateProvider<String?>((ref) => null);
final searchQueryProvider = StateProvider<String>((ref) => '');
final selectedMessageProvider = StateProvider<MimeMessage?>((ref) => null);
final selectionModeProvider = StateProvider<bool>((ref) => false);
final selectedIdsProvider = StateProvider<Set<String>>((ref) => <String>{});
final bulkBusyProvider = StateProvider<bool>((ref) => false);
final starredOnlyProvider = StateProvider<bool>((ref) => false);
final hiddenKeysProvider = StateProvider<Set<String>>((ref) => <String>{});
final unreadOnlyProvider = StateProvider<bool>((ref) => false);
final answeredOnlyProvider = StateProvider<bool>((ref) => false);

final foldersProvider = FutureProvider<List<Mailbox>>((ref) async {
  final account = ref.watch(currentAccountProvider);
  final service = ref.watch(mailServiceProvider);
  if (account == null || !service.isConnected) return [];
  return service.fetchFolders();
});

class MessagesState {
  final List<MimeMessage> items;
  final List<CachedMail> cached;
  final int page;
  final bool hasMore;
  final bool loading;
  final bool loadingMore;
  final int newCount;
  final String? error;

  const MessagesState({
    this.items = const [],
    this.cached = const [],
    this.page = 0,
    this.hasMore = true,
    this.loading = false,
    this.loadingMore = false,
    this.newCount = 0,
    this.error,
  });

  MessagesState copyWith({
    List<MimeMessage>? items,
    List<CachedMail>? cached,
    int? page,
    bool? hasMore,
    bool? loading,
    bool? loadingMore,
    int? newCount,
    String? error,
    bool clearError = false,
  }) =>
      MessagesState(
        items: items ?? this.items,
        cached: cached ?? this.cached,
        page: page ?? this.page,
        hasMore: hasMore ?? this.hasMore,
        loading: loading ?? this.loading,
        loadingMore: loadingMore ?? this.loadingMore,
        newCount: newCount ?? this.newCount,
        error: clearError ? null : (error ?? this.error),
      );
}

class MessagesNotifier extends StateNotifier<MessagesState> {
  final MailService _service;
  final List<MailService> _services;
  final bool _unified;
  final String? _folder;
  final String _accountId;
  final int _pageSize;
  final bool _collect;
  final bool _purge;
  final ProgressNotifier? progress;

  MessagesNotifier(this._service, this._services, this._unified, this._folder, this._accountId,
      this._pageSize, this._collect, this._purge, {this.progress})
      : super(const MessagesState());

  List<MailService> get _active =>
      (_unified ? _services : <MailService>[_service]).where((s) => s.isConnected).toList();

  String? get _path => _unified ? null : _folder;
  String get _cacheAccount => _unified ? 'ALL' : _accountId;

  void _persist(List<MimeMessage> list, {bool now = false}) {
    _cacheTimer?.cancel();
    if (!now) {
      _cacheTimer = Timer(const Duration(milliseconds: 900), () => _persist(list, now: true));
      return;
    }
    if (_collect && list.isNotEmpty) {
      final pairs = <List<String>>[];
      for (final m in list) {
        final snd = senderOf(m);
        if (snd != null && snd.email.isNotEmpty) {
          pairs.add(<String>[snd.personalName ?? '', snd.email]);
        }
      }
      if (pairs.isNotEmpty) ContactsStore.addSeenBatch(pairs);
    }
    final items = list
        .map((m) => CachedMail(
              uid: m.uid,
              account: accountOf(m) ?? _accountId,
              subject: subjectOf(m),
              fromName: senderOf(m)?.personalName ?? '',
              fromEmail: senderOf(m)?.email ?? '',
              date: dateTextOf(m),
              seen: m.isSeen,
            ))
        .toList();
    PrefsService.saveCache(_cacheAccount, _path ?? 'INBOX', items);
  }

Future<List<MimeMessage>> _fetch(int page) async {
    final acts = _active;
    final out = <MimeMessage>[];
    var full = false;
    progress?.begin(_unified ? 'Загрузка писем из всех ящиков' : 'Загрузка писем',
        total: acts.isEmpty ? 1 : acts.length);
    var i = 0;
    for (final s in acts) {
      try {
        final l = await s.fetchPage(folderPath: _path, page: page, pageSize: _pageSize);
        out.addAll(l);
        if (l.length >= _pageSize) full = true;
      } catch (_) {}
      i++;
      progress?.step('Письма: $i/${acts.length} · страница $page');
    }
    if (_unified) {
      out.sort((a, b) {
        final da = dateOf(a);
        final db = dateOf(b);
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return db.compareTo(da);
      });
    }
    _lastFull = full;
    progress?.finish('Готово');
    return dedupeMessages(out);
  }

  bool _lastFull = false;
  bool _fetching = false;
  Timer? _cacheTimer;

  Future<void> loadInitial() async {
    if (!mounted || _fetching) return;
    _fetching = true;
    final cached = await PrefsService.loadCache(_cacheAccount, _path ?? 'INBOX');
    if (!mounted) return;
    state = state.copyWith(loading: true, clearError: true, newCount: 0, cached: cached);
    try {
      if (_active.isEmpty) throw Exception('Нет подключённых аккаунтов');
      final list = await _fetch(1);
      if (!mounted) return;
      state = state.copyWith(
          items: dedupeMessages(list), cached: const [], page: 1, hasMore: _lastFull, loading: false);
      _persist(list);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(loading: false, error: '$e', cached: cached, hasMore: false);
    }
    _fetching = false;
  }

  Future<void> loadMore() async {
    if (!mounted) return;
    if (state.loading || state.loadingMore || !state.hasMore || state.items.isEmpty) return;
    state = state.copyWith(loadingMore: true);
    try {
      final next = state.page + 1;
      final list = await _fetch(next);
      if (!mounted) return;
      final known = state.items.map(msgKey).toSet();
      final fresh = list.where((m) => !known.contains(msgKey(m))).toList();
      final merged = dedupeMessages([...state.items, ...fresh]);
      if (_unified) {
        merged.sort((a, b) {
          final da = dateOf(a);
          final db = dateOf(b);
          if (da == null) return 1;
          if (db == null) return -1;
          return db.compareTo(da);
        });
      }
      state = state.copyWith(items: merged, page: next, hasMore: _lastFull, loadingMore: false);
      _persist(merged);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(loadingMore: false, hasMore: false, error: '$e');
    }
  }

  Future<void> checkForNew() async {
    if (!mounted) return;
    if (state.loading || state.loadingMore || state.items.isEmpty) return;
    try {
      final list = await _fetch(1);
      if (!mounted) return;
      final byKey = <String, MimeMessage>{};
      for (final m in state.items) {
        byKey[msgKey(m)] = m;
      }
      var flagsChanged = false;
      for (final srv in list) {
        final local = byKey[msgKey(srv)];
        if (local == null) continue;
        if (local.isSeen != srv.isSeen) {
          local.isSeen = srv.isSeen;
          flagsChanged = true;
        }
        if (local.isFlagged != srv.isFlagged) {
          local.isFlagged = srv.isFlagged;
          flagsChanged = true;
        }
      }
      final fresh = list.where((m) => !byKey.containsKey(msgKey(m))).toList();
      if (fresh.isEmpty && !flagsChanged) return;
      final merged = dedupeMessages([...fresh, ...state.items]);
      if (_unified) {
        merged.sort((a, b) {
          final da = dateOf(a);
          final db = dateOf(b);
          if (da == null) return 1;
          if (db == null) return -1;
          return db.compareTo(da);
        });
      }
      state = state.copyWith(items: merged, newCount: state.newCount + fresh.length);
      _persist(merged);
    } catch (_) {}
  }

  void clearNew() => state = state.copyWith(newCount: 0);

  void removeItems(Set<String> keys) {
    final removed = state.items.where((e) => keys.contains(msgKey(e))).toList();
    final items = state.items.where((e) => !keys.contains(msgKey(e))).toList();
    final cached = state.cached.where((c) => !keys.contains('${c.account}|${c.uid}')).toList();
    state = state.copyWith(items: items, cached: cached);
    _persist(items, now: true);
    if (_purge) {
      for (final m in removed) {
        MessageStore.remove(accountOf(m) ?? _accountId, _path, MessageStore.msgId(m));
      }
    }
  }

  void markSeenBulk(Set<String> keys, bool seen) {
    for (final m in state.items) {
      if (keys.contains(msgKey(m))) m.isSeen = seen;
    }
    state = state.copyWith(items: [...state.items]);
    _persist(state.items);
  }

  void markFlaggedBulk(Set<String> keys, bool flagged) {
    for (final m in state.items) {
      if (keys.contains(msgKey(m))) m.isFlagged = flagged;
    }
    state = state.copyWith(items: [...state.items]);
    _persist(state.items);
  }

  @override
  void dispose() {
    _cacheTimer?.cancel();
    super.dispose();
  }

  Future<void> refresh() => loadInitial();
}

final messagesProvider = StateNotifierProvider<MessagesNotifier, MessagesState>((ref) {
  final service = ref.watch(mailServiceProvider);
  final account = ref.watch(currentAccountProvider);
  final folder = ref.watch(selectedFolderPathProvider);
  final size = ref.watch(settingsProvider.select((s) => s.pageSize));
  final collect = ref.watch(settingsProvider.select((s) => s.collectContacts));
  final purge = ref.watch(settingsProvider.select((s) => s.purgeCacheOnDelete));
  final unified = ref.watch(unifiedProvider);
  final hub = ref.watch(hubProvider);
  ref.watch(hubRevisionProvider);
  final notifier = MessagesNotifier(service, hub.services, unified, folder,
      account?.id ?? 'none', size, collect, purge,
      progress: ref.read(progressProvider.notifier));
  final ready = unified ? hub.anyConnected : (account != null && service.isConnected);
  if (ready) Future.microtask(notifier.loadInitial);
  return notifier;
});

final visibleMessagesProvider = Provider<List<MimeMessage>>((ref) {
  final state = ref.watch(messagesProvider);
  final desc = ref.watch(settingsProvider.select((s) => s.newestFirst));
  final field = ref.watch(settingsProvider.select((s) => s.sortField));
  final starredOnly = ref.watch(starredOnlyProvider);
  final q = ref.watch(searchQueryProvider).trim().toLowerCase();

  final hidden = ref.watch(hiddenKeysProvider);
  var list = hidden.isEmpty ? state.items : state.items.where((e) => !hidden.contains(msgKey(e))).toList();
  final policy = ref.watch(senderPolicyProvider);
  final screening = ref.watch(settingsProvider.select((e) => e.screenNewSenders));
  list = list.where((e) {
    final em = (senderOf(e)?.email ?? '').toLowerCase();
    if (policy.blocked.contains(em)) return false;
    if (screening && policy.pending.contains(em)) return false;
    return true;
  }).toList();
  final labelFilter = ref.watch(labelFilterProvider);
  if (labelFilter != null) {
    final map = ref.watch(labelMapProvider);
    list = list.where((e) => (map[msgKey(e)] ?? const []).contains(labelFilter)).toList();
  }
  final snoozed = ref.watch(snoozedKeysProvider);
  if (snoozed.isNotEmpty) list = list.where((e) => !snoozed.contains(msgKey(e))).toList();
  if (ref.watch(todayOnlyProvider)) {
    final n = DateTime.now();
    list = list.where((e) {
      final d = dateOf(e);
      return d != null && d.year == n.year && d.month == n.month && d.day == n.day;
    }).toList();
  }
  if (starredOnly) list = list.where((m) => m.isFlagged).toList();
  if (ref.watch(unreadOnlyProvider)) list = list.where((m) => !m.isSeen).toList();
  if (ref.watch(answeredOnlyProvider)) list = list.where((m) => m.isAnswered).toList();
  if (q.isNotEmpty) {
    list = list.where((m) {
      final s = subjectOf(m).toLowerCase();
      final sender = senderOf(m);
      final email = (sender?.email ?? '').toLowerCase();
      final name = (sender?.personalName ?? '').toLowerCase();
      return s.contains(q) || email.contains(q) || name.contains(q);
    }).toList();
  }

  String senderLabel(MimeMessage m) {
    final s = senderOf(m);
    return (s?.personalName ?? s?.email ?? '').toLowerCase();
  }

  int compare(MimeMessage a, MimeMessage b) {
    switch (field) {
      case 'sender':
        return senderLabel(a).compareTo(senderLabel(b));
      case 'subject':
        return subjectOf(a).toLowerCase().compareTo(subjectOf(b).toLowerCase());
      default:
        return dateOf(a)!.compareTo(dateOf(b)!);
    }
  }

  if (field == 'date') {
    final dated = list.where((m) => dateOf(m) != null).toList();
    final undated = list.where((m) => dateOf(m) == null).toList();
    dated.sort(compare);
    return [...(desc ? dated.reversed.toList() : dated), ...undated];
  }
  final sorted = [...list]..sort(compare);
  return desc ? sorted.reversed.toList() : sorted;
});

final unreadCountProvider =
    Provider<int>((ref) => ref.watch(messagesProvider).items.where((m) => !m.isSeen).length);

final flaggedCountProvider =
    Provider<int>((ref) => ref.watch(messagesProvider).items.where((m) => m.isFlagged).length);

String threadKey(MimeMessage m) {
  var s = subjectOf(m).toLowerCase().trim();
  s = s.replaceAll(RegExp(r'^((re|fwd|fw|ответ|пересылка)\s*:\s*)+'), '');
  s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s.isEmpty ? '(без темы)' : s;
}

class MailThread {
  final String key;
  final List<MimeMessage> messages;

  MailThread(this.key, List<MimeMessage> source)
      : messages = [...source]
          ..sort((a, b) {
            final da = dateOf(a);
            final db = dateOf(b);
            if (da == null && db == null) return 0;
            if (da == null) return 1;
            if (db == null) return -1;
            return db.compareTo(da);
          });

  MimeMessage get latest => messages.first;
  int get unread => messages.where((m) => !m.isSeen).length;
  bool get flagged => messages.any((m) => m.isFlagged);

  String get title {
    final s = subjectOf(latest)
        .replaceAll(RegExp(r'^((Re|Fwd|FW|Ответ|Пересылка)\s*:\s*)+', caseSensitive: false), '')
        .trim();
    return s.isEmpty ? '(без темы)' : s;
  }
}

final threadsProvider = Provider<List<MailThread>>((ref) {
  final list = ref.watch(visibleMessagesProvider);
  final map = <String, List<MimeMessage>>{};
  for (final m in list) {
    map.putIfAbsent(threadKey(m), () => <MimeMessage>[]).add(m);
  }
  return map.entries.map((e) => MailThread(e.key, e.value)).toList();
});

class AccountsNotifier extends StateNotifier<List<NexusMailAccount>> {
  AccountsNotifier([List<NexusMailAccount>? initial]) : super(_uniq(initial ?? const []));

  static List<NexusMailAccount> _uniq(List<NexusMailAccount> list) {
    final by = <String, NexusMailAccount>{};
    for (final a in list) {
      final k = a.email.trim().toLowerCase();
      final old = by[k];
      by[k] = (old == null || old.needsPassword) ? a : old;
    }
    return by.values.toList();
  }

  void addAccount(NexusMailAccount a) {
    a = a.copyWith(updatedAt: DateTime.now());
    state = [...state, a];
    StorageService.saveAccounts(state);
    ContactsStore.syncAccounts([a]);
  }

  void upsertAccount(NexusMailAccount a) {
    a = a.copyWith(updatedAt: DateTime.now());
    final i = state.indexWhere((e) => e.id == a.id);
    state = i >= 0 ? [...state.sublist(0, i), a, ...state.sublist(i + 1)] : [...state, a];
    StorageService.saveAccounts(state);
    ContactsStore.syncAccounts([a]);
  }

  void removeAccount(String id) {
    state = state.where((e) => e.id != id).toList();
    StorageService.saveAccounts(state);
  }

  int mergeCloud(List<NexusMailAccount> incoming) {
    final byEmail = <String, NexusMailAccount>{};
    for (final a in state) {
      byEmail[a.email.toLowerCase()] = a;
    }
    var changed = 0;
    for (final c in incoming) {
      final key = c.email.toLowerCase();
      final local = byEmail[key];
      if (local == null) {
        byEmail[key] = c;
        changed++;
      } else if (c.updatedAt.isAfter(local.updatedAt)) {
        byEmail[key] = c.copyWith(
          id: local.id,
          password: local.password,
          signatureImage: local.signatureImage,
        );
        changed++;
      }
    }
    state = _uniq(byEmail.values.toList());
    StorageService.saveAccounts(state);
    ContactsStore.syncAccounts(state);
    return changed;
  }
}
