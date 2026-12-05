import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../services/mail_service.dart';
import '../models/account.dart';

final mailServiceProvider = Provider<MailService>((ref) => MailService());

final accountsProvider = StateNotifierProvider<AccountsNotifier, List<NexusMailAccount>>((ref) {
  return AccountsNotifier();
});

final currentAccountProvider = StateProvider<NexusMailAccount?>((ref) => null);

final foldersProvider = FutureProvider<List<Mailbox>>((ref) async {
  final service = ref.watch(mailServiceProvider);
  if (!service.isConnected) return [];
  return await service.fetchFolders();
});

final messagesProvider = FutureProvider<List<MimeMessage>>((ref) async {
  final service = ref.watch(mailServiceProvider);
  if (!service.isConnected) return [];
  return await service.fetchMessages(count: 30);
});

class AccountsNotifier extends StateNotifier<List<NexusMailAccount>> {
  AccountsNotifier() : super([]);

  void addAccount(NexusMailAccount account) {
    state = [...state, account];
  }

  void removeAccount(String id) {
    state = state.where((a) => a.id != id).toList();
  }
}
