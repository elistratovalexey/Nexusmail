import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/account.dart';
import '../../providers/mail_providers.dart';
import '../../providers/settings_providers.dart';
import '../../services/cloud_service.dart';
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
            OutlinedButton.icon(
              onPressed: accounts.isEmpty
                  ? null
                  : () => Share.share(CloudService.encode(accounts)),
              icon: const Icon(Icons.ios_share),
              label: const Text('Поделиться JSON'),
            ),
          ]),
          const SizedBox(height: 8),
          Text('В облако уходит всё, кроме паролей: имя, email, серверы, порты, логин, SSL.',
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
