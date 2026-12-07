import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../services/mail_service.dart';
import '../services/storage_service.dart';
import '../services/prefs_service.dart';
import '../services/contacts_store.dart';
import '../models/account.dart';
import '../models/cached_mail.dart';
import 'settings_providers.dart';

String msgKey(MimeMessage m) => '${m.uid ?? m.sequenceId ?? m.hashCode}';

MailAddress? senderOf(MimeMessage m) {
  final list = m.from ?? m.envelope?.from;
  return (list != null && list.isNotEmpty) ? list.first : null;
}

String subjectOf(MimeMessage m) => m.decodeSubject() ?? m.envelope?.subject ?? 'Без темы';

String dateTextOf(MimeMessage m) {
  final d = m.decodeDate();
  if (d != null) {
    final s = d.toString();
    return s.length >= 16 ? s.substring(0, 16) : s;
  }
  final raw = m.envelope?.date;
  return raw == null ? '' : raw.toString();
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
  final String? _folder;
  final String _accountId;
  final int _pageSize;
  final bool _collect;

  MessagesNotifier(this._service, this._folder, this._accountId, this._pageSize, this._collect)
      : super(const MessagesState());

  void _persist(List<MimeMessage> list) {
    if (_collect) {
      for (final m in list) {
        final snd = senderOf(m);
        if (snd != null && snd.email.isNotEmpty) {
          ContactsStore.addSeen(snd.personalName ?? '', snd.email);
        }
      }
    }
    final items = list
        .map((m) => CachedMail(
              uid: m.uid,
              subject: subjectOf(m),
              fromName: senderOf(m)?.personalName ?? '',
              fromEmail: senderOf(m)?.email ?? '',
              date: dateTextOf(m),
              seen: m.isSeen,
            ))
        .toList();
    PrefsService.saveCache(_accountId, _folder ?? 'INBOX', items);
  }

Future<void> loadInitial() async {
    if (!mounted) return;
    final cached = await PrefsService.loadCache(_accountId, _folder ?? 'INBOX');
    if (!mounted) return;
    state = state.copyWith(loading: true, clearError: true, newCount: 0, cached: cached);
    try {
      final list = await _service.fetchPage(folderPath: _folder, page: 1, pageSize: _pageSize);
      if (!mounted) return;
      state = state.copyWith(
          items: list, cached: const [], page: 1, hasMore: list.length >= _pageSize, loading: false);
      _persist(list);
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(loading: false, error: '$e', cached: cached, hasMore: false);
    }
  }

  Future<void> loadMore() async {
    if (!mounted) return;
    if (state.loading || state.loadingMore || !state.hasMore || state.items.isEmpty) return;
    state = state.copyWith(loadingMore: true);
    try {
      final next = state.page + 1;
      final list = await _service.fetchPage(folderPath: _folder, page: next, pageSize: _pageSize);
      if (!mounted) return;
      final known = state.items.map((m) => m.uid ?? m.sequenceId).toSet();
      final fresh = list.where((m) => !known.contains(m.uid ?? m.sequenceId)).toList();
      final merged = [...state.items, ...fresh];
      state = state.copyWith(items: merged, page: next, hasMore: list.length >= _pageSize, loadingMore: false);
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
      final list = await _service.fetchPage(folderPath: _folder, page: 1, pageSize: _pageSize);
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
      final merged = [...fresh, ...state.items];
      state = state.copyWith(items: merged, newCount: state.newCount + fresh.length);
      _persist(merged);
    } catch (_) {}
  }

  void clearNew() => state = state.copyWith(newCount: 0);

  void removeItems(Set<String> keys) {
    final items = state.items.where((e) => !keys.contains(msgKey(e))).toList();
    state = state.copyWith(items: items);
    _persist(items);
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

  Future<void> refresh() => loadInitial();
}

final messagesProvider = StateNotifierProvider<MessagesNotifier, MessagesState>((ref) {
  final service = ref.watch(mailServiceProvider);
  final account = ref.watch(currentAccountProvider);
  final folder = ref.watch(selectedFolderPathProvider);
  final size = ref.watch(settingsProvider.select((s) => s.pageSize));
  final collect = ref.watch(settingsProvider.select((s) => s.collectContacts));
  final notifier = MessagesNotifier(service, folder, account?.id ?? 'none', size, collect);
  if (account != null && service.isConnected) {
    Future.microtask(notifier.loadInitial);
  }
  return notifier;
});

final visibleMessagesProvider = Provider<List<MimeMessage>>((ref) {
  final state = ref.watch(messagesProvider);
  final desc = ref.watch(settingsProvider.select((s) => s.newestFirst));
  final field = ref.watch(settingsProvider.select((s) => s.sortField));
  final starredOnly = ref.watch(starredOnlyProvider);
  final q = ref.watch(searchQueryProvider).trim().toLowerCase();

  var list = state.items;
  if (starredOnly) list = list.where((m) => m.isFlagged).toList();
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
        final da = dateOf(a)!;
        final db = dateOf(b)!;
        return da.compareTo(db);
    }
  }

  if (field == 'date') {
    final dated = list.where((m) => dateOf(m) != null).toList();
    final undated = list.where((m) => dateOf(m) == null).toList();
    dated.sort(compare);
    final ordered = desc ? dated.reversed.toList() : dated;
    return [...ordered, ...undated];
  }

  final sorted = [...list]..sort(compare);
  return desc ? sorted.reversed.toList() : sorted;
});

final unreadCountProvider = Provider<int>((ref) {
  return ref.watch(messagesProvider).items.where((m) => !m.isSeen).length;
});

final flaggedCountProvider = Provider<int>((ref) {
  return ref.watch(messagesProvider).items.where((m) => m.isFlagged).length;
});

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
  AccountsNotifier([List<NexusMailAccount>? initial]) : super(initial ?? []);

  void addAccount(NexusMailAccount a) {
    state = [...state, a];
    StorageService.saveAccounts(state);
    ContactsStore.syncAccounts([a]);
  }


  void upsertAccount(NexusMailAccount a) {
    final i = state.indexWhere((e) => e.id == a.id);
    state = i >= 0
        ? [...state.sublist(0, i), a, ...state.sublist(i + 1)]
        : [...state, a];
    StorageService.saveAccounts(state);
    ContactsStore.syncAccounts([a]);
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
      } else {
        byEmail[key] = c.copyWith(id: local.id, password: local.password);
        changed++;
      }
    }
    state = byEmail.values.toList();
    StorageService.saveAccounts(state);
    return changed;
  }

  void removeAccount(String id) {
    state = state.where((e) => e.id != id).toList();
    StorageService.saveAccounts(state);
  }
}
