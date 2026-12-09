import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/caldav_providers.dart';
import '../../providers/mail_providers.dart';
import '../../services/caldav_service.dart';
import '../../services/caldav_store.dart';
import '../../services/mail_dates.dart';
import '../tb_theme.dart';

class CalDavScreen extends ConsumerStatefulWidget {
  const CalDavScreen({super.key});
  @override
  ConsumerState<CalDavScreen> createState() => _CalDavScreenState();
}

class _CalDavScreenState extends ConsumerState<CalDavScreen> {
  bool _auto = true;

  @override
  void initState() {
    super.initState();
    CalDavStore.autoEnabled().then((v) {
      if (mounted) setState(() => _auto = v);
      ref.read(caldavAutoProvider.notifier).state = v;
    });
  }

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _add() async {
    final accounts = ref.read(accountsProvider);
    if (accounts.isEmpty) {
      _toast('Сначала добавьте почтовый ящик');
      return;
    }
    var acc = accounts.first;
    final url = TextEditingController(text: CalDavService.presetFor(acc.email));
    final user = TextEditingController(text: acc.email);
    final pass = TextEditingController(text: acc.password);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Календарь почтового сервиса'),
          content: SizedBox(
            width: 460,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                initialValue: acc.id,
                decoration: const InputDecoration(labelText: 'Ящик'),
                items: accounts
                    .map((a) => DropdownMenuItem(value: a.id, child: Text(a.email, overflow: TextOverflow.ellipsis)))
                    .toList(),
                onChanged: (id) {
                  if (id == null) return;
                  set(() {
                    acc = accounts.firstWhere((a) => a.id == id);
                    url.text = CalDavService.presetFor(acc.email);
                    user.text = acc.email;
                    pass.text = acc.password;
                  });
                },
              ),
              const SizedBox(height: 12),
              TextField(controller: url, decoration: const InputDecoration(labelText: 'Адрес CalDAV')),
              const SizedBox(height: 12),
              TextField(controller: user, decoration: const InputDecoration(labelText: 'Логин')),
              const SizedBox(height: 12),
              TextField(
                controller: pass,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Пароль приложения'),
              ),
              const SizedBox(height: 10),
              const Text(
                'Яндекс: caldav.yandex.ru, Mail.ru: caldav.mail.ru. '
                'Используйте пароль приложения из настроек почты. Gmail требует OAuth и не поддерживается.',
                style: TextStyle(fontSize: 11.5),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Подключить')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    if (url.text.trim().isEmpty || user.text.trim().isEmpty) {
      _toast('Заполните адрес и логин');
      return;
    }
    final s = CalDavSource(
      id: 'cd_${DateTime.now().microsecondsSinceEpoch}',
      accountId: acc.id,
      label: acc.email,
      url: url.text.trim(),
      user: user.text.trim(),
      password: pass.text,
    );
    await ref.read(caldavSourcesProvider.notifier).upsert(s);
    ref.read(caldavBusyProvider.notifier).state = true;
    try {
      final n = await CalDavSync.syncSource(ref, s);
      _toast('Календарь подключён, событий: $n');
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) ref.read(caldavBusyProvider.notifier).state = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final sources = ref.watch(caldavSourcesProvider);
    final busy = ref.watch(caldavBusyProvider);
    final status = ref.watch(caldavStatusProvider);
    final books = ref.watch(calBooksProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Календари из почты'),
        actions: [
          IconButton(
            tooltip: 'Собрать приглашения из писем',
            icon: const Icon(Icons.mark_email_read_outlined),
            onPressed: busy
                ? null
                : () async {
                    ref.read(caldavBusyProvider.notifier).state = true;
                    final n = await CalDavSync.harvestMail(ref);
                    if (mounted) ref.read(caldavBusyProvider.notifier).state = false;
                    _toast('Из писем добавлено событий: $n');
                  },
          ),
          IconButton(
            tooltip: 'Синхронизировать всё',
            icon: busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync),
            onPressed: busy
                ? null
                : () async {
                    final n = await CalDavSync.syncAll(ref);
                    _toast('Обновлено событий: $n');
                  },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FilledButton.icon(
            onPressed: busy ? null : _add,
            icon: const Icon(Icons.add_link),
            label: const Text('Подключить календарь почты'),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Автоматическая синхронизация'),
            subtitle: const Text('Каждые несколько минут подтягивать календари и приглашения'),
            value: _auto,
            onChanged: (v) async {
              setState(() => _auto = v);
              ref.read(caldavAutoProvider.notifier).state = v;
              await CalDavStore.setAuto(v);
            },
          ),
          if (status.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(status, style: TextStyle(fontSize: 12, color: Tb.accent(context))),
            ),
          const Divider(height: 24),
          if (sources.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                Icon(Icons.calendar_month_outlined, size: 48, color: Tb.muted(context)),
                const SizedBox(height: 12),
                const Text('Пока ничего не подключено', style: TextStyle(fontSize: 15)),
                const SizedBox(height: 6),
                Text(
                  'Подключите CalDAV вашего почтового сервиса — календари появятся в общем списке '
                  'и будут обновляться сами. Приглашения из писем собираются отдельной кнопкой.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: Tb.muted(context)),
                ),
              ]),
            ),
          ...sources.map((s) {
            final own = books.where((b) => b.id.startsWith('cd-${s.id}-')).toList();
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.cloud_outlined, size: 18, color: Tb.accent(context)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(s.label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                    Switch(
                      value: s.enabled,
                      onChanged: (v) => ref.read(caldavSourcesProvider.notifier).upsert(s.copyWith(enabled: v)),
                    ),
                  ]),
                  Text(s.url, style: TextStyle(fontSize: 11.5, color: Tb.muted(context))),
                  const SizedBox(height: 4),
                  Text(
                    s.lastSync == null ? 'Ещё не синхронизировано' : 'Обновлено ${MailDates.full(s.lastSync!)}',
                    style: TextStyle(fontSize: 11.5, color: Tb.muted(context)),
                  ),
                  if (own.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: own
                          .map((b) => Chip(
                                visualDensity: VisualDensity.compact,
                                avatar: CircleAvatar(backgroundColor: b.tint, radius: 6),
                                label: Text(b.name.split(' · ').first, style: const TextStyle(fontSize: 11)),
                              ))
                          .toList(),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () async {
                              ref.read(caldavBusyProvider.notifier).state = true;
                              try {
                                final n = await CalDavSync.syncSource(ref, s);
                                _toast('Обновлено: $n');
                              } catch (e) {
                                _toast('Ошибка: $e');
                              } finally {
                                if (mounted) ref.read(caldavBusyProvider.notifier).state = false;
                              }
                            },
                      icon: const Icon(Icons.refresh, size: 15),
                      label: const Text('Обновить'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await ref.read(caldavSourcesProvider.notifier).remove(s.id);
                        for (final b in own) {
                          await ref.read(calBooksProvider.notifier).remove(b.id);
                        }
                        _toast('Источник отключён');
                      },
                      icon: const Icon(Icons.link_off, size: 15),
                      label: const Text('Отключить'),
                    ),
                  ]),
                ]),
              ),
            );
          }),
        ],
      ),
    );
  }
}
