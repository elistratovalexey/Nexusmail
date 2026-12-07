import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/contact.dart';
import '../../providers/contacts_providers.dart';
import '../../services/contacts_sync.dart';

class ContactEditScreen extends ConsumerStatefulWidget {
  final Contact? contact;
  const ContactEditScreen({super.key, this.contact});
  @override
  ConsumerState<ContactEditScreen> createState() => _ContactEditScreenState();
}

class _ContactEditScreenState extends ConsumerState<ContactEditScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _company = TextEditingController();
  final _notes = TextEditingController();

  @override
  void initState() {
    super.initState();
    final c = widget.contact;
    if (c != null) {
      _name.text = c.name;
      _email.text = c.email;
      _phone.text = c.phone;
      _company.text = c.company;
      _notes.text = c.notes;
    }
  }

  InputDecoration _d(String l) =>
      InputDecoration(labelText: l, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)));

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final c = Contact(
      id: widget.contact?.id ?? 'c_${DateTime.now().microsecondsSinceEpoch}',
      name: _name.text.trim(),
      email: _email.text.trim(),
      phone: _phone.text.trim(),
      company: _company.text.trim(),
      notes: _notes.text.trim(),
      source: widget.contact?.source ?? 'manual',
      updatedAt: DateTime.now(),
    );
    await ref.read(contactsProvider.notifier).upsert(c);
    await autoSyncContacts(ref);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.contact == null ? 'Новый контакт' : 'Контакт'),
        actions: [IconButton(tooltip: 'Сохранить', icon: const Icon(Icons.check), onPressed: _save)],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _form,
          child: Column(children: [
            TextFormField(controller: _name, decoration: _d('Имя')),
            const SizedBox(height: 12),
            TextFormField(
              controller: _email,
              decoration: _d('Email'),
              keyboardType: TextInputType.emailAddress,
              validator: (v) => (v ?? '').contains('@') ? null : 'Некорректный email',
            ),
            const SizedBox(height: 12),
            TextFormField(controller: _phone, decoration: _d('Телефон'), keyboardType: TextInputType.phone),
            const SizedBox(height: 12),
            TextFormField(controller: _company, decoration: _d('Организация')),
            const SizedBox(height: 12),
            TextFormField(controller: _notes, decoration: _d('Заметки'), maxLines: 4),
            const SizedBox(height: 20),
            FilledButton.icon(onPressed: _save, icon: const Icon(Icons.save), label: const Text('Сохранить')),
          ]),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _company.dispose();
    _notes.dispose();
    super.dispose();
  }
}
