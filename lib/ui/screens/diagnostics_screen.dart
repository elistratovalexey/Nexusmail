import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/mail_providers.dart';
import '../../services/app_log.dart';
import '../../services/cloud_autosync.dart';
import '../../services/message_store.dart';
import '../tb_theme.dart';

class DiagnosticsScreen extends ConsumerStatefulWidget {
  const DiagnosticsScreen({super.key});
  @override
  ConsumerState<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends ConsumerState<DiagnosticsScreen> {
  Map<String, int> _cache = const {'count': 0, 'bytes': 0};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    MessageStore.stats().then((v) { if (mounted) setState(() => _cache = v); });
  }

  Future<void> _reconnect() async {
    setState(() => _busy = true);
    AppLog.add('diag', 'Проверка соединений запущена вручную');
    await ref.read(hubProvider).sync(ref.read(accountsProvider),
        primary: ref.read(mailServiceProvider), currentId: ref.read(currentAccountProvider)?.id);
    ref.read(hubRevisionProvider.notifier).state++;
    await CloudAutoSync.syncNow(ref);
    final c = await MessageStore.stats();
    if (mounted) setState(() { _cache = c; _busy = false; });
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(appVersionProvider).asData?.value ?? '';
    final accs = ref.watch(accountsProvider);
    final st = ref.watch(messagesProvider);
    final sync = ref.watch(cloudSyncStateProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Диагностика'),
        actions: [
          IconButton(
            tooltip: 'Проверить соединения',
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.network_check),
            onPressed: _busy ? null : _reconnect,
          ),
          IconButton(
            tooltip: 'Скопировать отчёт',
            icon: const Icon(Icons.copy_all_outlined),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: 'NexusMail $v\n${AppLog.report()}'));
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Отчёт скопирован')));
            },
          ),
          IconButton(
            tooltip: 'Очистить журнал',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: () => AppLog.clear(),
          ),
        ],
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          color: Tb.pane(context),
          padding: const EdgeInsets.all(12),
          child: Wrap(spacing: 16, runSpacing: 6, children: [
            Text('Версия $v', style: const TextStyle(fontSize: 12)),
            Text('Аккаунтов: ${accs.length}', style: const TextStyle(fontSize: 12)),
            Text('Писем в списке: ${st.items.length}', style: const TextStyle(fontSize: 12)),
            Text('Кэш: ${_cache['count']} писем · ${((_cache['bytes'] ?? 0) / 1048576).toStringAsFixed(1)} МБ',
                style: const TextStyle(fontSize: 12)),
            if (sync.isNotEmpty) Text(sync, style: TextStyle(fontSize: 12, color: Tb.accent(context))),
          ]),
        ),
        Divider(height: 1, color: Tb.border(context)),
        Expanded(
          child: ValueListenableBuilder<List<LogEntry>>(
            valueListenable: AppLog.notifier,
            builder: (ctx, items, _) => items.isEmpty
                ? Center(child: Text('Журнал пуст', style: TextStyle(color: Tb.muted(context))))
                : ListView.separated(
                    itemCount: items.length,
                    separatorBuilder: (_, __) => Divider(height: 1, color: Tb.border(context)),
                    itemBuilder: (c, i) {
                      final e = items[i];
                      final bad = e.text.toLowerCase().contains('ошибк') ||
                          e.text.toLowerCase().contains('exception') ||
                          e.text.toLowerCase().contains('не удал');
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(e.line.substring(0, 8),
                              style: TextStyle(fontSize: 11, color: Tb.muted(context), fontFamily: 'monospace')),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: Tb.accent(context).withValues(alpha: .15),
                              borderRadius: BorderRadius.circular(3),
                            ),
                            child: Text(e.tag, style: const TextStyle(fontSize: 10)),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SelectableText(e.text,
                                style: TextStyle(fontSize: 12, color: bad ? Tb.danger : Tb.text(context))),
                          ),
                        ]),
                      );
                    },
                  ),
          ),
        ),
      ]),
    );
  }
}
