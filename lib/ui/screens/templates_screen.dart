import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/quick_template.dart';
import '../../providers/templates_providers.dart';

class TemplatesScreen extends ConsumerWidget {
  const TemplatesScreen({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, [QuickTemplate? t]) async {
    final title = TextEditingController(text: t?.title ?? '');
    final text = TextEditingController(text: t?.text ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t == null ? 'Новый шаблон' : 'Шаблон'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, decoration: const InputDecoration(labelText: 'Название')),
            const SizedBox(height: 12),
            TextField(
              controller: text,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Текст', border: OutlineInputBorder()),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Сохранить')),
        ],
      ),
    );
    if (ok == true && title.text.trim().isNotEmpty) {
      await ref.read(templatesProvider.notifier).upsert(QuickTemplate(
            id: t?.id ?? 't_${DateTime.now().microsecondsSinceEpoch}',
            title: title.text.trim(),
            text: text.text,
          ));
    }
    title.dispose();
    text.dispose();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(templatesProvider);
    return Scaffold(
      appBar: AppBar(title: Text('Шаблоны · ${list.length}')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Шаблон'),
      ),
      body: list.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                    'Шаблонов нет. Добавьте частые фразы — они вставляются в письмо одной кнопкой.',
                    textAlign: TextAlign.center),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 90),
              itemCount: list.length,
              itemBuilder: (ctx, i) {
                final t = list[i];
                return Card(
                  margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: ListTile(
                    leading: const Icon(Icons.bolt_outlined),
                    title: Text(t.title),
                    subtitle: Text(t.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                    onTap: () => _edit(context, ref, t),
                    trailing: IconButton(
                      tooltip: 'Удалить',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => ref.read(templatesProvider.notifier).remove(t.id),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
