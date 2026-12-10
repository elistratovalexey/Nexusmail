import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'models/account.dart';
import 'providers/mail_providers.dart';
import 'providers/settings_providers.dart';
import 'services/mail_service.dart';
import 'services/storage_service.dart';
import 'services/prefs_service.dart';
import 'services/contacts_store.dart';
import 'ui/mail_list_view.dart';
import 'ui/tb_theme.dart';
import 'services/launch_args.dart';
import 'services/desktop_integration.dart';
import 'providers/launch_providers.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  ErrorWidget.builder = (FlutterErrorDetails details) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        color: const Color(0xFF2A1215),
        padding: const EdgeInsets.all(12),
        alignment: Alignment.topLeft,
        child: SingleChildScrollView(
          child: Text(
            'Ошибка отрисовки:\n${details.exceptionAsString()}',
            style: const TextStyle(
              color: Color(0xFFFFB4AB),
              fontSize: 12,
              decoration: TextDecoration.none,
              fontWeight: FontWeight.normal,
            ),
          ),
        ),
      ),
    );
  };

  final accounts = await StorageService.loadAccounts();
  final settings = AppSettings.fromJson(await PrefsService.loadSettings());
  await ContactsStore.syncAccounts(accounts);

  final service = MailService();
  NexusMailAccount? current;
  for (final a in accounts) {
    if (a.needsPassword) continue;
    try {
      await service.connect(a);
      current = a;
      break;
    } catch (_) {
      continue;
    }
  }

  if (args.contains('--install-desktop')) {
    await DesktopIntegration.install();
    await DesktopIntegration.setPinned(true);
    stdout.writeln('NexusMail установлен в меню и закреплён в доке.');
    return;
  }
  await DesktopIntegration.ensureInstalled();

  final intent = LaunchIntent.parse(args);

  runApp(ProviderScope(
    overrides: [
      launchIntentProvider.overrideWith((ref) => intent),
      mailServiceProvider.overrideWithValue(service),
      accountsProvider.overrideWith((ref) => AccountsNotifier(accounts)),
      currentAccountProvider.overrideWith((ref) => current),
      settingsProvider.overrideWith((ref) => SettingsNotifier(settings)),
    ],
    child: const NexusMailApp(),
  ));
}

class NexusMailApp extends ConsumerWidget {
  const NexusMailApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(settingsProvider.select((s) => s.themeMode));
    return MaterialApp(
      title: 'NexusMail',
      debugShowCheckedModeBanner: false,
      theme: Tb.light(),
      darkTheme: Tb.dark(),
      themeMode: mode,
      home: const AdaptiveMailList(),
    );
  }
}
