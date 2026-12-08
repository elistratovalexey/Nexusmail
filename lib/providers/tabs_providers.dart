import 'package:enough_mail/enough_mail.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'mail_providers.dart';

class MailTab {
  final String id;
  final String title;
  final MimeMessage? message;
  final String? folderPath;
  const MailTab({required this.id, required this.title, this.message, this.folderPath});
}

const mailTabId = 'tab-mail';

class TabsNotifier extends StateNotifier<List<MailTab>> {
  TabsNotifier() : super(const [MailTab(id: mailTabId, title: 'Почта')]);

  void openMessage(MimeMessage m, String? folder) {
    final id = 'msg-${msgKey(m)}';
    if (!state.any((t) => t.id == id)) {
      state = [...state, MailTab(id: id, title: subjectOf(m), message: m, folderPath: folder)];
    }
  }

  void close(String id) {
    if (id == mailTabId) return;
    state = state.where((t) => t.id != id).toList();
  }

  void closeOthers(String id) {
    state = state.where((t) => t.id == mailTabId || t.id == id).toList();
  }

  void renameMailTab(String title) {
    state = [for (final t in state) t.id == mailTabId ? MailTab(id: t.id, title: title) : t];
  }
}

final tabsProvider = StateNotifierProvider<TabsNotifier, List<MailTab>>((ref) => TabsNotifier());
final activeTabProvider = StateProvider<String>((ref) => mailTabId);
