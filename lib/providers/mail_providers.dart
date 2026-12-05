import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/mail_service.dart';
import '../models/account.dart';

final mailServiceProvider = Provider<MailService>((ref) {
  return MailService();
});

final accountsProvider = StateNotifierProvider<AccountsNotifier, List<MailAccount>>((ref) {
  return AccountsNotifier();
});

final currentAccountProvider = StateProvider<MailAccount?>((ref) => null);

final foldersProvider = FutureProvider<List<Mailbox>>((ref) async {
  final mailService = ref.watch(mailServiceProvider);
  return await mailService.fetchFolders();
});

final messagesProvider = FutureProvider<List<Message>>((ref) async {
  final mailService = ref.watch(mailServiceProvider);
  return await mailService.fetchMessages();
});

class AccountsNotifier extends StateNotifier<List<MailAccount>> {
  AccountsNotifier() : super([]);

  void addAccount(MailAccount account) {
    state = [...state, account];
  }

  void removeAccount(String id) {
    state = state.where((acc) => acc.id != id).toList();
  }
}
