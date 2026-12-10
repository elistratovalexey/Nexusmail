import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/mail_providers.dart';
import '../providers/settings_providers.dart';
import 'cloud_service.dart';
import 'app_log.dart';
import 'contacts_sync.dart';
import 'rules_sync.dart';
import 'signature_sync.dart';
import '../providers/calendar_providers.dart';

final cloudSyncStateProvider = StateProvider<String>((ref) => '');

class CloudAutoSync {
  static Timer? _debounce;
  static bool suspended = false;
  static bool _busy = false;

  static CloudConfig _cfg(WidgetRef ref) {
    final s = ref.read(settingsProvider);
    return CloudConfig(url: s.cloudUrl, user: s.cloudUser, password: s.cloudPassword);
  }

  static bool _enabled(WidgetRef ref) {
    final s = ref.read(settingsProvider);
    return s.cloudAuto && s.cloudUrl.trim().isNotEmpty;
  }

  static void schedule(WidgetRef ref) {
    if (suspended || !_enabled(ref)) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 1500), () => push(ref));
  }

  static Future<void> push(WidgetRef ref) async {
    if (_busy || !_enabled(ref)) return;
    _busy = true;
    ref.read(cloudSyncStateProvider.notifier).state = 'Выгрузка в облако…';
    try {
      final cfg = _cfg(ref);
      final accounts = ref.read(accountsProvider);
      await CloudService.upload(cfg, accounts);
      await SignatureSync.uploadAll(cfg, accounts);
      await autoSyncContacts(ref);
      await autoSyncRules(ref);
      await CalendarCloud.push(ref);
      await CalendarCloud.pull(ref);
      ref.read(cloudSyncStateProvider.notifier).state =
          'Синхронизировано ${DateTime.now().hour.toString().padLeft(2, '0')}:'
          '${DateTime.now().minute.toString().padLeft(2, '0')}';
    } catch (e) {
      AppLog.add('cloud', '$e');
      ref.read(cloudSyncStateProvider.notifier).state = 'Ошибка синхронизации: $e';
    } finally {
      _busy = false;
    }
  }

  static Future<int> pull(WidgetRef ref) async {
    if (_busy || !_enabled(ref)) return 0;
    _busy = true;
    suspended = true;
    ref.read(cloudSyncStateProvider.notifier).state = 'Загрузка из облака…';
    var changed = 0;
    try {
      final cfg = _cfg(ref);
      final cloud = await CloudService.download(cfg);
      if (cloud.isNotEmpty) {
        changed = ref.read(accountsProvider.notifier).mergeCloud(cloud);
        for (final c in cloud) {
          if (!c.signatureImage.startsWith('nexusmail-signatures/')) continue;
          final local = await SignatureSync.download(cfg, c.signatureImage, c.id);
          if (local == null) continue;
          for (final a in ref.read(accountsProvider)) {
            if (a.email.toLowerCase() == c.email.toLowerCase()) {
              ref.read(accountsProvider.notifier).upsertAccount(
                  a.copyWith(signatureImage: local, signature: c.signature));
              break;
            }
          }
        }
      }
      ref.read(cloudSyncStateProvider.notifier).state =
          'Синхронизировано ${DateTime.now().hour.toString().padLeft(2, '0')}:'
          '${DateTime.now().minute.toString().padLeft(2, '0')}';
    } catch (e) {
      AppLog.add('cloud', '$e');
      ref.read(cloudSyncStateProvider.notifier).state = 'Ошибка синхронизации: $e';
    } finally {
      suspended = false;
      _busy = false;
    }
    return changed;
  }

  static Future<void> syncNow(WidgetRef ref) async {
    await pull(ref);
    await push(ref);
  }
}
