import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/contact.dart';
import '../services/contacts_store.dart';

class ContactsNotifier extends StateNotifier<List<Contact>> {
  ContactsNotifier() : super(const []) {
    reload();
  }

  Future<void> reload() async {
    final l = await ContactsStore.load();
    l.sort((a, b) => a.display.toLowerCase().compareTo(b.display.toLowerCase()));
    if (mounted) state = l;
  }

  Future<void> upsert(Contact c) async {
    await ContactsStore.upsert(c);
    await reload();
  }

  Future<void> remove(String id) async {
    await ContactsStore.remove(id);
    await reload();
  }

  Future<int> merge(List<Contact> incoming) async {
    final n = await ContactsStore.merge(incoming);
    await reload();
    return n;
  }
}

final contactsProvider = StateNotifierProvider<ContactsNotifier, List<Contact>>((ref) => ContactsNotifier());

final contactQueryProvider = StateProvider<String>((ref) => '');

final filteredContactsProvider = Provider<List<Contact>>((ref) {
  final all = ref.watch(contactsProvider);
  final q = ref.watch(contactQueryProvider).trim().toLowerCase();
  if (q.isEmpty) return all;
  return all.where((c) {
    return c.display.toLowerCase().contains(q) ||
        c.email.toLowerCase().contains(q) ||
        c.company.toLowerCase().contains(q) ||
        c.phone.toLowerCase().contains(q);
  }).toList();
});
