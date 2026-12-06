import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../services/mail_service.dart';
import '../services/storage_service.dart';
import '../models/account.dart';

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

final foldersProvider = FutureProvider<List<Mailbox>>((ref) async {
  final account = ref.watch(currentAccountProvider);
  final service = ref.watch(mailServiceProvider);
  if (account == null || !service.isConnected) return [];
  return service.fetchFolders();
});

class MessagesState {
  final List<MimeMessage> items;
  final int page;
  final bool hasMore;
  final bool loading;
  final bool loadingMore;
  final String? error;
  const MessagesState({
    this.items = const [],
    this.page = 0,
    this.hasMore = true,
    this.loading = false,
    this.loadingMore = false,
    this.error,
  });
}

class MessagesNotifier extends StateNotifier<MessagesState> {
  final MailService _service;
  final String? _folder;
  static const int pageSize = 30;

  MessagesNotifier(this._service, this._folder) : super(const MessagesState());

  Future<void> loadInitial() async {
    if (!mounted) return;
    state = const MessagesState(loading: true);
    try {
      final list = await _service.fetchPage(folderPath: _folder, page: 1, pageSize: pageSize);
      if (!mounted) return;
      state = MessagesState(items: list, page: 1, hasMore: list.length >= pageSize);
    } catch (e) {
      if (!mounted) return;
      state = MessagesState(error: '$e', hasMore: false);
    }
  }

  Future<void> loadMore() async {
    if (!mounted) return;
    if (state.loading || state.loadingMore || !state.hasMore) return;
    state = MessagesState(items: state.items, page: state.page, hasMore: state.hasMore, loadingMore: true);
    try {
      final next = state.page + 1;
      final list = await _service.fetchPage(folderPath: _folder, page: next, pageSize: pageSize);
      if (!mounted) return;
      final seen = state.items.map((m) => m.uid ?? m.sequenceId).toSet();
      final fresh = list.where((m) => !seen.contains(m.uid ?? m.sequenceId)).toList();
      state = MessagesState(items: [...state.items, ...fresh], page: next, hasMore: list.length >= pageSize);
    } catch (e) {
      if (!mounted) return;
      state = MessagesState(items: state.items, page: state.page, hasMore: false, error: '$e');
    }
  }

  void removeItems(Set<String> keys) {
    state = MessagesState(
      items: state.items.where((e) => !keys.contains(msgKey(e))).toList(),
      page: state.page,
      hasMore: state.hasMore,
    );
  }

  void markSeenBulk(Set<String> keys, bool seen) {
    for (final m in state.items) {
      if (keys.contains(msgKey(m))) m.isSeen = seen;
    }
    state = MessagesState(items: [...state.items], page: state.page, hasMore: state.hasMore);
  }

  Future<void> refresh() => loadInitial();
}

final messagesProvider = StateNotifierProvider<MessagesNotifier, MessagesState>((ref) {
  final service = ref.watch(mailServiceProvider);
  final account = ref.watch(currentAccountProvider);
  final folder = ref.watch(selectedFolderPathProvider);
  final notifier = MessagesNotifier(service, folder);
  if (account != null && service.isConnected) {
    Future.microtask(notifier.loadInitial);
  }
  return notifier;
});

final visibleMessagesProvider = Provider<List<MimeMessage>>((ref) {
  final state = ref.watch(messagesProvider);
  final q = ref.watch(searchQueryProvider).trim().toLowerCase();
  if (q.isEmpty) return state.items;
  return state.items.where((m) {
    final s = subjectOf(m).toLowerCase();
    final sender = senderOf(m);
    final email = (sender?.email ?? '').toLowerCase();
    final name = (sender?.personalName ?? '').toLowerCase();
    return s.contains(q) || email.contains(q) || name.contains(q);
  }).toList();
});

class AccountsNotifier extends StateNotifier<List<NexusMailAccount>> {
  AccountsNotifier([List<NexusMailAccount>? initial]) : super(initial ?? []);

  void addAccount(NexusMailAccount a) {
    state = [...state, a];
    StorageService.saveAccounts(state);
  }

  void removeAccount(String id) {
    state = state.where((e) => e.id != id).toList();
    StorageService.saveAccounts(state);
  }
}
