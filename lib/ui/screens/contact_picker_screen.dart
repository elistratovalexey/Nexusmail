import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/contact.dart';
import '../../providers/contacts_providers.dart';

class ContactPickerScreen extends ConsumerStatefulWidget {
  const ContactPickerScreen({super.key});
  @override
  ConsumerState<ContactPickerScreen> createState() => _ContactPickerScreenState();
}

class _ContactPickerScreenState extends ConsumerState<ContactPickerScreen> {
  final Set<String> _sel = {};
  String _q = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(contactsProvider.notifier).reload());
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(contactsProvider);
    final q = _q.trim().toLowerCase();
    final list = q.isEmpty
        ? all
        : all.where((c) => c.display.toLowerCase().contains(q) || c.email.toLowerCase().contains(q)).toList();
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text('Выбрано: ${_sel.length}'),
        actions: [
          FilledButton(
            onPressed: _sel.isEmpty
                ? null
                : () {
                    final picked = all.where((c) => _sel.contains(c.id)).toList();
                    Navigator.pop(context, picked);
                  },
            child: const Text('Добавить'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Поиск контакта...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
            ),
            onChanged: (v) => setState(() => _q = v),
          ),
        ),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('Контактов нет'))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (ctx, i) {
                    final c = list[i];
                    final on = _sel.contains(c.id);
                    return CheckboxListTile(
                      value: on,
                      onChanged: (v) => setState(() => v == true ? _sel.add(c.id) : _sel.remove(c.id)),
                      secondary: CircleAvatar(backgroundColor: cs.primary, child: Text(c.initial, style: TextStyle(color: cs.onPrimary))),
                      title: Text(c.display, overflow: TextOverflow.ellipsis),
                      subtitle: Text(c.email, overflow: TextOverflow.ellipsis),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
