import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/outbox_providers.dart';
import '../../services/file_opener.dart';
import '../../services/mail_dates.dart';

class OutboxScreen extends ConsumerStatefulWidget {
  const OutboxScreen({super.key});
  @override
  ConsumerState<OutboxScreen> createState() => _OutboxScreenState();
}

class _OutboxScreenState extends ConsumerState<OutboxScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(outboxProvider.notifier).reload());
  }

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  String _sz(int b) {
    if (b < 1024) return '$b Б';
    if (b < 1048576) return '${(b / 1024).toStringAsFixed(1)} КБ';
    return '${(b / 1048576).toStringAsFixed(1)} МБ';
  }

  Future<void> _flush() async {
    setState(() => _busy = true);
    try {
      final n = await ref.read(outboxProvider.notifier).flush(ref);
      _toast(n == 0 ? 'Ничего не отправлено (нет сети или писем)' : 'Отправлено: $n');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(outboxProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text('Исходящие · ${items.length}'),
        actions: [
          IconButton(
            tooltip: 'Отправить все',
            icon: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.send),
            onPressed: _busy ? null : _flush,
          ),
        ],
      ),
      body: items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.outbox_outlined, size: 64, color: cs.primary),
                  const SizedBox(height: 16),
                  const Text('Очередь пуста', style: TextStyle(fontSize: 18)),
                  const SizedBox(height: 8),
                  const Text(
                      'Если письмо написано без сети, оно попадает сюда и уходит автоматически '
                      'при следующем подключении.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
                ]),
              ),
            )
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (ctx, i) {
                final it = items[i];
                final d = it.createdAt;
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: ListTile(
                    leading: Icon(it.lastError.isEmpty ? Icons.schedule_send : Icons.error_outline,
                        color: it.lastError.isEmpty ? cs.primary : cs.error),
                    title: Text(it.subject.isEmpty ? '(без темы)' : it.subject,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(
                        '${it.to} · ${MailDates.full(d)} · ${_sz(it.size)}'
                        '${it.attempts > 0 ? " · попыток ${it.attempts}" : ""}'
                        '${it.sendAfter == null ? "" : "\nЗапланировано: ${MailDates.full(it.sendAfter!)}"}'
                        '${it.lastError.isEmpty ? "" : "\n${it.lastError}"}'),
                    isThreeLine: it.lastError.isNotEmpty,
                    trailing: PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'now') { await ref.read(outboxProvider.notifier).sendNow(it.id); await _flush(); }
                        if (v == 'send') await _flush();
                        if (v == 'open') {
                          final err = await FileOpener.open(it.path);
                          if (err != null) _toast('Не удалось открыть: $err');
                        }
                        if (v == 'del') {
                          await ref.read(outboxProvider.notifier).remove(it.id);
                          _toast('Удалено из очереди');
                        }
                      },
                      itemBuilder: (ctx) => const [
                        PopupMenuItem(value: 'send', child: Text('Отправить все сейчас')),
                        if (it.sendAfter != null) const PopupMenuItem(value: 'now', child: Text('Снять расписание и отправить')),
                        PopupMenuItem(value: 'open', child: Text('Открыть файл .eml')),
                        PopupMenuItem(value: 'del', child: Text('Удалить')),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
