import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../services/mail_service.dart';
import '../services/storage_service.dart';
import '../models/account.dart';

final mailServiceProvider = Provider<MailService>((ref) => MailService());

final accountsProvider =
    StateNotifierProvider<AccountsNotifier, List<NexusMailAccount>>((ref) => AccountsNotifier());

final currentAccountProvider = StateProvider<NexusMailAccount?>((ref) => null);

final selectedFolderPathProvider = StateProvider<String?>((ref) => null);

final searchQueryProvider = StateProvider<String>((ref) => '');

final foldersProvider = FutureProvider<List<Mailbox>>((ref) async {
  final account = ref.watch(currentAccountProvider);
  final service = ref.watch(mailServiceProvider);
  if (account == null || !service.isConnected) return [];
  return service.fetchFolders();
});

final messagesProvider = FutureProvider<List<MimeMessage>>((ref) async {
  final account = ref.watch(currentAccountProvider);
  final path = ref.watch(selectedFolderPathProvider);
  final service = ref.watch(mailServiceProvider);
  if (account == null || !service.isConnected) return [];
  return service.fetchMessages(folderPath: path, count: 50);
});

final visibleMessagesProvider = Provider<List<MimeMessage>>((ref) {
  final all = ref.watch(messagesProvider).asData?.value ?? <MimeMessage>[];
  final q = ref.watch(searchQueryProvider).trim().toLowerCase();
  if (q.isEmpty) return all;
  return all.where((m) {
    final subject = (m.decodeSubject() ?? '').toLowerCase();
    final email = (m.from?.first?.email ?? '').toLowerCase();
    final name = (m.from?.first?.personalName ?? '').toLowerCase();
    return subject.contains(q) || email.contains(q) || name.contains(q);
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
