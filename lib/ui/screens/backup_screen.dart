import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_selector/file_selector.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../providers/contacts_providers.dart';
import '../../providers/mail_providers.dart';
import '../../providers/rules_providers.dart';
import '../../providers/settings_providers.dart';
import '../../services/backup_service.dart';
import '../../services/cloud_service.dart';
import 'settings_screen.dart';

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});
  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  bool _busy = false;

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  CloudConfig get _cfg {
    final s = ref.read(settingsProvider);
    return CloudConfig(url: s.cloudUrl, user: s.cloudUser, password: s.cloudPassword);
  }

  String _build() => BackupService.encode(
        accounts: ref.read(accountsProvider),
        contacts: ref.read(contactsProvider),
        rules: ref.read(rulesProvider),
        settings: ref.read(settingsProvider).toJson(),
      );

  Future<void> _apply(BackupData d) async {
    final a = ref.read(accountsProvider.notifier).mergeCloud(d.accounts);
    final c = await ref.read(contactsProvider.notifier).merge(d.contacts);
    for (final r in d.rules) {
      await ref.read(rulesProvider.notifier).upsert(r);
    }
    if (d.settings.isNotEmpty) {
      final merged = Map<String, dynamic>.from(ref.read(settingsProvider).toJson());
      d.settings.forEach((k, v) {
        if (k != 'cloudPassword') merged[k] = v;
      });
      ref.read(settingsProvider.notifier).update(AppSettings.fromJson(merged));
    }
    _toast('Восстановлено: аккаунты $a, контакты $c, правила ${d.rules.length}');
  }

  Future<void> _run(Future<void> Function() task) async {
    setState(() => _busy = true);
    try {
      await task();
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider).length;
    final contacts = ref.watch(contactsProvider).length;
    final rules = ref.watch(rulesProvider).length;
    final s = ref.watch(settingsProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Резервная копия'),
        actions: [
          IconButton(
            tooltip: 'Настройки облака',
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                colors: [Color(0xFF2F6BFF), Color(0xFF00C2D1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Один файл со всеми данными',
                  style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Text('Аккаунты: $accounts · Контакты: $contacts · Правила: $rules · Настройки',
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 4),
              Text(s.cloudUrl.trim().isEmpty ? 'Облако не настроено' : s.cloudUrl,
                  style: const TextStyle(color: Colors.white70, fontSize: 12), overflow: TextOverflow.ellipsis),
            ]),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Облако', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 6),
                Text('Файл ${BackupService.cloudFile} рядом с базой аккаунтов и адресной книгой.',
                    style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  FilledButton.icon(
                    onPressed: (_busy || s.cloudUrl.trim().isEmpty)
                        ? null
                        : () => _run(() async {
                              await CloudService.putJson(_cfg, BackupService.cloudFile, _build());
                              _toast('Копия выгружена в облако');
                            }),
                    icon: const Icon(Icons.cloud_upload),
                    label: const Text('Выгрузить'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: (_busy || s.cloudUrl.trim().isEmpty)
                        ? null
                        : () => _run(() async {
                              final body = await CloudService.getJson(_cfg, BackupService.cloudFile);
                              if (body == null) {
                                _toast('В облаке копии пока нет');
                              } else {
                                await _apply(BackupService.decode(body));
                              }
                            }),
                    icon: const Icon(Icons.cloud_download),
                    label: const Text('Загрузить'),
                  ),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Файл на устройстве', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final dir = await getTemporaryDirectory();
                              final stamp = DateTime.now().toIso8601String().substring(0, 10);
                              final f = File('${dir.path}${Platform.pathSeparator}nexusmail-backup-$stamp.json');
                              await f.writeAsString(_build(), flush: true);
                              await Share.shareXFiles([XFile(f.path)], text: 'Резервная копия NexusMail');
                            }),
                    icon: const Icon(Icons.save_alt),
                    label: const Text('Сохранить в файл'),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                              final x = await openFile();
                              if (x == null) return;
                              await _apply(BackupService.decode(await x.readAsString()));
                            }),
                    icon: const Icon(Icons.file_open_outlined),
                    label: const Text('Восстановить из файла'),
                  ),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: cs.errorContainer, borderRadius: BorderRadius.circular(16)),
            child: const Text(
                'Пароли почтовых ящиков и пароль облака в копию не попадают. После восстановления '
                'на новом устройстве откройте «Аккаунты» → «Изменить» и введите пароли приложений заново.',
                style: TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }
}
