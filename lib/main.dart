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

Future<void> main() async {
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
            'Ошибка отрисовки:\n\${details.exceptionAsString()}',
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
  if (accounts.isNotEmpty) {
    try {
      await service.connect(accounts.first);
      current = accounts.first;
    } catch (_) {
      current = null;
    }
  }
  runApp(ProviderScope(
    overrides: [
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
    final seed = Color(ref.watch(settingsProvider.select((s) => s.accentSeed)));
    return MaterialApp(
      title: 'NexusMail',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed),
        useMaterial3: true,
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark),
        useMaterial3: true,
        cardTheme: CardThemeData(
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      themeMode: mode,
      home: const AdaptiveMailList(),
    );
  }
}
