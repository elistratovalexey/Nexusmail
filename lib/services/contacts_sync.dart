import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/contacts_providers.dart';
import '../providers/settings_providers.dart';
import 'cloud_service.dart';
import 'contacts_store.dart';

Future<void> autoSyncContacts(WidgetRef ref) async {
  final s = ref.read(settingsProvider);
  if (!s.cloudAuto || s.cloudUrl.trim().isEmpty) return;
  try {
    await CloudService.putJson(
      CloudConfig(url: s.cloudUrl, user: s.cloudUser, password: s.cloudPassword),
      ContactsStore.cloudFile,
      ContactsStore.encode(ref.read(contactsProvider)),
    );
  } catch (_) {}
}
