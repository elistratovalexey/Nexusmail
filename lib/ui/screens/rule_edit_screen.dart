import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/mail_rule.dart';
import '../../providers/mail_providers.dart';
import '../../providers/rules_providers.dart';
import '../../services/rules_sync.dart';

class RuleEditScreen extends ConsumerStatefulWidget {
  final MailRule? rule;
  const RuleEditScreen({super.key, this.rule});
  @override
  ConsumerState<RuleEditScreen> createState() => _RuleEditScreenState();
}

class _RuleEditScreenState extends ConsumerState<RuleEditScreen> {
  final _form = GlobalKey<FormState>();
  final _contains = TextEditingController();
  final _folder = TextEditingController();
  String _field = 'any';
  String _action = 'seen';
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    final r = widget.rule;
    if (r != null) {
      _contains.text = r.contains;
      _folder.text = r.targetFolder;
      _field = r.field;
      _action = r.action;
      _enabled = r.enabled;
    }
  }

  InputDecoration _d(String l) =>
      InputDecoration(labelText: l, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)));

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    if (_action == 'move' && _folder.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Выберите папку назначения')));
      return;
    }
    final r = MailRule(
      id: widget.rule?.id ?? 'r_${DateTime.now().microsecondsSinceEpoch}',
      enabled: _enabled,
      field: _field,
      contains: _contains.text.trim(),
      action: _action,
      targetFolder: _folder.text.trim(),
    );
    await ref.read(rulesProvider.notifier).upsert(r);
    await autoSyncRules(ref);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final folders = ref.watch(foldersProvider).asData?.value ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.rule == null ? 'Новое правило' : 'Правило'),
        actions: [IconButton(tooltip: 'Сохранить', icon: const Icon(Icons.check), onPressed: _save)],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<String>(
              initialValue: _field,
              decoration: _d('Где искать'),
              items: const [
                DropdownMenuItem(value: 'any', child: Text('Везде (отправитель и тема)')),
                DropdownMenuItem(value: 'from', child: Text('Отправитель')),
                DropdownMenuItem(value: 'subject', child: Text('Тема')),
              ],
              onChanged: (v) => setState(() => _field = v ?? 'any'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _contains,
              decoration: _d('Содержит текст'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Введите текст для поиска' : null,
            ),
            const SizedBox(height: 20),
            DropdownButtonFormField<String>(
              initialValue: _action,
              decoration: _d('Действие'),
              items: const [
                DropdownMenuItem(value: 'seen', child: Text('Отметить прочитанным')),
                DropdownMenuItem(value: 'flag', child: Text('Пометить звездой')),
                DropdownMenuItem(value: 'move', child: Text('Переместить в папку')),
                DropdownMenuItem(value: 'delete', child: Text('Удалить в корзину')),
              ],
              onChanged: (v) => setState(() => _action = v ?? 'seen'),
            ),
            if (_action == 'move') ...[
              const SizedBox(height: 12),
              if (folders.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: folders.any((f) => f.path == _folder.text) ? _folder.text : null,
                  decoration: _d('Папка назначения'),
                  items: folders
                      .map((f) => DropdownMenuItem(value: f.path, child: Text(f.path, overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) => setState(() => _folder.text = v ?? ''),
                )
              else
                TextFormField(controller: _folder, decoration: _d('Путь папки (например Archive)')),
            ],
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Правило включено'),
              value: _enabled,
              onChanged: (v) => setState(() => _enabled = v),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Сохранить')),
          ]),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _contains.dispose();
    _folder.dispose();
    super.dispose();
  }
}
