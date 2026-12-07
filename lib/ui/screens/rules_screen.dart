import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/mail_rule.dart';
import '../../providers/mail_providers.dart';
import '../../providers/rules_providers.dart';
import '../../services/rules_engine.dart';
import '../../services/rules_sync.dart';
import '../../services/cloud_service.dart';
import 'rule_edit_screen.dart';

class RulesScreen extends ConsumerStatefulWidget {
  const RulesScreen({super.key});
  @override
  ConsumerState<RulesScreen> createState() => _RulesScreenState();
}

class _RulesScreenState extends ConsumerState<RulesScreen> {
  bool _busy = false;

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _cloudUp() async {
    setState(() => _busy = true);
    try {
      await CloudService.putJson(cloudFromSettings(ref), rulesCloudFile, encodeRules(ref.read(rulesProvider)));
      _toast('Правила выгружены в облако');
    } catch (e) { _toast('Ошибка: $e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _cloudDown() async {
    setState(() => _busy = true);
    try {
      final n = await downloadRules(ref);
      _toast(n == 0 ? 'В облаке правил нет' : 'Загружено правил: $n');
    } catch (e) { _toast('Ошибка: $e'); }
    finally { if (mounted) setState(() => _busy = false); }
  }

  Future<void> _applyNow() async {
    setState(() => _busy = true);
    try {
      final items = ref.read(messagesProvider).items;
      final n = await RulesEngine.apply(ref, items, folderPath: ref.read(selectedFolderPathProvider));
      _toast(n == 0 ? 'Совпадений нет' : 'Правила применены: $n');
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(MailRule r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить правило?'),
        content: Text(r.title),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(rulesProvider.notifier).remove(r.id);
    await autoSyncRules(ref);
  }

  @override
  Widget build(BuildContext context) {
    final rules = ref.watch(rulesProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('Правила · ${rules.length}'),
        actions: [
          IconButton(
            tooltip: 'Выгрузить правила',
            icon: const Icon(Icons.cloud_upload_outlined),
            onPressed: _busy ? null : _cloudUp,
          ),
          IconButton(
            tooltip: 'Загрузить правила',
            icon: const Icon(Icons.cloud_download_outlined),
            onPressed: _busy ? null : _cloudDown,
          ),
          IconButton(
            tooltip: 'Применить к загруженным письмам',
            icon: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.play_arrow),
            onPressed: _busy ? null : _applyNow,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RuleEditScreen())),
        icon: const Icon(Icons.add),
        label: const Text('Правило'),
      ),
      body: rules.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.rule_folder_outlined, size: 64, color: cs.primary),
                  const SizedBox(height: 16),
                  const Text('Правил пока нет', style: TextStyle(fontSize: 18)),
                  const SizedBox(height: 8),
                  const Text(
                      'Правила применяются к новым письмам при автопроверке во «Входящих»: '
                      'отмечают прочитанным, ставят звезду, перемещают или удаляют.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
                ]),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 90),
              itemCount: rules.length,
              itemBuilder: (ctx, i) {
                final r = rules[i];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: ListTile(
                    leading: Icon(
                      r.action == 'move'
                          ? Icons.drive_file_move
                          : r.action == 'delete'
                              ? Icons.delete_outline
                              : r.action == 'flag'
                                  ? Icons.star_outline
                                  : Icons.mark_email_read_outlined,
                      color: r.enabled ? cs.primary : Colors.grey,
                    ),
                    title: Text(r.title, overflow: TextOverflow.ellipsis),
                    subtitle: Text(r.actionTitle, overflow: TextOverflow.ellipsis),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Switch(
                        value: r.enabled,
                        onChanged: (v) async {
                          await ref.read(rulesProvider.notifier).upsert(r.copyWith(enabled: v));
                          await autoSyncRules(ref);
                        },
                      ),
                      PopupMenuButton<String>(
                        onSelected: (v) {
                          if (v == 'up') { ref.read(rulesProvider.notifier).move(i, -1).then((_) => autoSyncRules(ref)); }
                          if (v == 'down') { ref.read(rulesProvider.notifier).move(i, 1).then((_) => autoSyncRules(ref)); }
                          if (v == 'edit') {
                            Navigator.push(context, MaterialPageRoute(builder: (_) => RuleEditScreen(rule: r)));
                          }
                          if (v == 'del') _delete(r);
                        },
                        itemBuilder: (ctx) => const [
                          PopupMenuItem(value: 'up', child: Text('Выше')),
                          PopupMenuItem(value: 'down', child: Text('Ниже')),
                          PopupMenuItem(value: 'edit', child: Text('Изменить')),
                          PopupMenuItem(value: 'del', child: Text('Удалить')),
                        ],
                      ),
                    ]),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RuleEditScreen(rule: r))),
                  ),
                );
              },
            ),
    );
  }
}
