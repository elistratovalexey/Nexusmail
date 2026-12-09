import 'package:flutter/material.dart';
import 'signature_screen.dart';
import '../../services/secrets_vault.dart';
import 'package:path_provider/path_provider.dart';
import 'package:file_selector/file_selector.dart';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/account.dart';
import '../../providers/mail_providers.dart';
import '../../providers/settings_providers.dart';
import '../../services/cloud_service.dart';
import '../../services/cloud_autosync.dart';
import 'add_account_screen.dart';
import 'settings_screen.dart';

class AccountsScreen extends ConsumerStatefulWidget {
  const AccountsScreen({super.key});
  @override
  ConsumerState<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends ConsumerState<AccountsScreen> {
  bool _busy = false;

  CloudConfig get _cfg {
    final s = ref.read(settingsProvider);
    return CloudConfig(url: s.cloudUrl, user: s.cloudUser, password: s.cloudPassword);
  }

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<String?> _askPass(String title, {bool confirm = false}) async {
    final c1 = TextEditingController();
    final c2 = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: c1, obscureText: true, autofocus: true,
              decoration: const InputDecoration(labelText: 'Парольная фраза')),
          if (confirm) ...[
            const SizedBox(height: 10),
            TextField(controller: c2, obscureText: true,
                decoration: const InputDecoration(labelText: 'Повторите фразу')),
          ],
          const SizedBox(height: 10),
          const Text('Файл шифруется AES-256-GCM. Без фразы восстановить пароли невозможно.',
              style: TextStyle(fontSize: 12)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Продолжить')),
        ],
      ),
    );
    if (ok != true) return null;
    final a = c1.text;
    if (a.length < 6) { _toast('Фраза слишком короткая (минимум 6 символов)'); return null; }
    if (confirm && a != c2.text) { _toast('Фразы не совпадают'); return null; }
    return a;
  }

  Future<void> _exportSecrets() async {
    final pass = await _askPass('Защитите файл паролей', confirm: true);
    if (pass == null) return;
    setState(() => _busy = true);
    try {
      final body = SecretsVault.encrypt(ref.read(accountsProvider), pass);
      final name = 'nexusmail-secrets-${DateTime.now().toIso8601String().substring(0, 10)}.json';
      if (Platform.isAndroid || Platform.isIOS) {
        final dir = await getTemporaryDirectory();
        final f = File('${dir.path}${Platform.pathSeparator}$name');
        await f.writeAsString(body, flush: true);
        await Share.shareXFiles([XFile(f.path)], text: 'Зашифрованные пароли NexusMail');
      } else {
        final loc = await getSaveLocation(suggestedName: name);
        if (loc == null) { _toast('Сохранение отменено'); return; }
        await File(loc.path).writeAsString(body, flush: true);
        _toast('Сохранено: ${loc.path}');
      }
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importSecrets() async {
    final x = await openFile();
    if (x == null) return;
    final pass = await _askPass('Введите фразу файла паролей');
    if (pass == null) return;
    setState(() => _busy = true);
    try {
      final rows = SecretsVault.decrypt(await x.readAsString(), pass);
      var n = 0;
      for (final r in rows) {
        final email = (r['email'] ?? '').toLowerCase();
        for (final a in ref.read(accountsProvider)) {
          if (a.email.toLowerCase() == email) {
            ref.read(accountsProvider.notifier).upsertAccount(
                a.copyWith(password: r['password'] ?? a.password, username: r['username'] ?? a.username));
            n++;
            break;
          }
        }
      }
      await ref.read(hubProvider).sync(ref.read(accountsProvider),
          primary: ref.read(mailServiceProvider), currentId: ref.read(currentAccountProvider)?.id);
      ref.read(hubRevisionProvider.notifier).state++;
      _toast('Пароли восстановлены для аккаунтов: $n');
    } catch (e) {
      _toast('Не удалось расшифровать: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _upload() async {
    setState(() => _busy = true);
    try {
      await CloudService.upload(_cfg, ref.read(accountsProvider));
      _toast('Аккаунты выгружены в облако (без паролей)');
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final list = await CloudService.download(_cfg);
      if (list.isEmpty) {
        _toast('В облаке пока нет сохранённых аккаунтов');
      } else {
        final n = ref.read(accountsProvider.notifier).mergeCloud(list);
        _toast('Загружено аккаунтов: $n. Пароли нужно ввести заново.');
      }
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _use(NexusMailAccount a) async {
    if (a.needsPassword) {
      _toast('Сначала укажите пароль для ${a.email}');
      return;
    }
    setState(() => _busy = true);
    try {
      final service = ref.read(mailServiceProvider);
      await service.disconnect();
      await service.connect(a);
      ref.read(currentAccountProvider.notifier).state = a;
      ref.read(selectedFolderPathProvider.notifier).state = null;
      ref.read(selectedMessageProvider.notifier).state = null;
      ref.invalidate(foldersProvider);
      _toast('Активный аккаунт: ${a.email}');
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(NexusMailAccount a) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить аккаунт?'),
        content: Text('${a.email} будет удалён с этого устройства.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true) return;
    ref.read(accountsProvider.notifier).removeAccount(a.id);
    if (ref.read(currentAccountProvider)?.id == a.id) {
      await ref.read(mailServiceProvider).disconnect();
      ref.read(currentAccountProvider.notifier).state = null;
      ref.invalidate(foldersProvider);
    }
    _toast('Аккаунт удалён');
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 130, child: Text(k, style: const TextStyle(fontSize: 12, color: Colors.grey))),
          Expanded(child: SelectableText(v, style: const TextStyle(fontSize: 13))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final accounts = ref.watch(accountsProvider);
    final current = ref.watch(currentAccountProvider);
    final s = ref.watch(settingsProvider);
    final cs = Theme.of(context).colorScheme;
    final syncState = ref.watch(cloudSyncStateProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Почтовые аккаунты'),
        actions: [
          IconButton(
            tooltip: 'Добавить аккаунт',
            icon: const Icon(Icons.add),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddAccountScreen())),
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
            child: Row(children: [
              const Icon(Icons.cloud_outlined, color: Colors.white, size: 30),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Облако аккаунтов',
                      style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
                  Text(
                    s.cloudUrl.trim().isEmpty ? 'Адрес не задан — откройте настройки' : s.cloudUrl,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text('Автосинхронизация: ${s.cloudAuto ? "включена" : "выключена"}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12)),
                ]),
              ),
              IconButton(
                tooltip: 'Настройки облака',
                icon: const Icon(Icons.settings, color: Colors.white),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
              ),
            ]),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.icon(
              onPressed: (_busy || !s.cloudUrl.trim().isNotEmpty) ? null : _upload,
              icon: const Icon(Icons.cloud_upload),
              label: const Text('Выгрузить'),
            ),
            FilledButton.tonalIcon(
              onPressed: (_busy || !s.cloudUrl.trim().isNotEmpty) ? null : _download,
              icon: const Icon(Icons.cloud_download),
              label: const Text('Загрузить'),
            ),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : () async {
                setState(() => _busy = true);
                await CloudAutoSync.syncNow(ref);
                if (mounted) setState(() => _busy = false);
              },
              icon: const Icon(Icons.sync),
              label: const Text('Синхронизировать сейчас'),
            ),
            OutlinedButton.icon(
              onPressed: (_busy || accounts.isEmpty) ? null : _exportSecrets,
              icon: const Icon(Icons.key_outlined),
              label: const Text('Выгрузить пароли'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : _importSecrets,
              icon: const Icon(Icons.key_off_outlined),
              label: const Text('Загрузить пароли'),
            ),
            OutlinedButton.icon(
              onPressed: accounts.isEmpty
                  ? null
                  : () => Share.share(CloudService.encode(accounts)),
              icon: const Icon(Icons.ios_share),
              label: const Text('Поделиться JSON'),
            ),
          ]),
          const SizedBox(height: 8),
          if (syncState.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(syncState, style: TextStyle(fontSize: 12, color: cs.primary)),
            ),
          Text('В облако уходит всё, кроме паролей. Пароли можно выгрузить отдельным зашифрованным файлом на устройство.',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          if (accounts.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('Аккаунтов пока нет')),
            ),
          ...accounts.map((a) {
            final active = current?.id == a.id;
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ExpansionTile(
                leading: Icon(active ? Icons.verified : Icons.mail_outline, color: active ? cs.primary : null),
                title: Text(a.email, overflow: TextOverflow.ellipsis),
                subtitle: Text(a.name.isEmpty ? a.username : a.name, overflow: TextOverflow.ellipsis),
                trailing: a.needsPassword
                    ? const Icon(Icons.warning_amber, color: Colors.orange)
                    : null,
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                children: [
                  _row('ID', a.id),
                  _row('Имя', a.name),
                  _row('Email', a.email),
                  _row('Логин', a.username),
                  _row('IMAP', '${a.imapHost}:${a.imapPort}'),
                  _row('SMTP', '${a.smtpHost}:${a.smtpPort}'),
                  _row('SSL/TLS', a.useSSL ? 'включён' : 'выключен'),
                  _row('Пароль', a.needsPassword ? 'не задан — введите заново' : 'задан (скрыт, только на устройстве)'),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.tonalIcon(
                      onPressed: _busy ? null : () => _use(a),
                      icon: const Icon(Icons.login),
                      label: const Text('Сделать активным'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => AddAccountScreen(existing: a))),
                      icon: const Icon(Icons.edit),
                      label: const Text('Изменить'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SignatureScreen(account: a))),
                      icon: const Icon(Icons.draw_outlined),
                      label: const Text('Подпись'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _delete(a),
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Удалить'),
                    ),
                  ]),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
