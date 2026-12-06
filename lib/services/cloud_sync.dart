import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/mail_providers.dart';
import '../providers/settings_providers.dart';
import 'cloud_service.dart';

Future<void> autoSyncAccounts(WidgetRef ref) async {
  final s = ref.read(settingsProvider);
  if (!s.cloudAuto || s.cloudUrl.trim().isEmpty) return;
  try {
    await CloudService.upload(
      CloudConfig(url: s.cloudUrl, user: s.cloudUser, password: s.cloudPassword),
      ref.read(accountsProvider),
    );
  } catch (_) {}
}
