import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/contact.dart';
import '../models/account.dart';

class ContactsStore {
  static const _key = 'nexusmail_contacts';
  static const cloudFile = 'nexusmail-contacts.json';

  static String _k(String e) => e.trim().toLowerCase();

  static Future<List<Contact>> load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final l = jsonDecode(raw) as List;
      return l.map((e) => Contact.fromJson(Map<String, dynamic>.from(e as Map))).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<Contact> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(list.map((e) => e.toJson()).toList()));
  }

  static Future<void> upsert(Contact c) async {
    if (c.email.trim().isEmpty) return;
    final list = await load();
    final i = list.indexWhere((e) => _k(e.email) == _k(c.email));
    if (i >= 0) {
      final old = list[i];
      list[i] = old.copyWith(
        name: c.name.isNotEmpty ? c.name : old.name,
        phone: c.phone.isNotEmpty ? c.phone : old.phone,
        company: c.company.isNotEmpty ? c.company : old.company,
        notes: c.notes.isNotEmpty ? c.notes : old.notes,
        source: old.source == 'manual' ? 'manual' : c.source,
        updatedAt: DateTime.now(),
      );
    } else {
      list.add(c);
    }
    await save(list);
  }

  static Future<void> addSeen(String name, String email) async {
    if (email.trim().isEmpty) return;
    final list = await load();
    if (list.any((e) => _k(e.email) == _k(email))) return;
    list.add(Contact(
      id: 'm_${DateTime.now().microsecondsSinceEpoch}',
      name: name,
      email: email.trim(),
      source: 'mail',
      updatedAt: DateTime.now(),
    ));
    await save(list);
  }


  static Future<int> addSeenBatch(List<List<String>> pairs) async {
    if (pairs.isEmpty) return 0;
    final list = await load();
    final known = <String>{};
    for (final c in list) {
      known.add(_k(c.email));
    }
    var added = 0;
    for (final pr in pairs) {
      final name = pr.isNotEmpty ? pr[0] : '';
      final email = pr.length > 1 ? pr[1].trim() : '';
      if (email.isEmpty || known.contains(_k(email))) continue;
      known.add(_k(email));
      list.add(Contact(
        id: 'm_${DateTime.now().microsecondsSinceEpoch}_$added',
        name: name,
        email: email,
        source: 'mail',
        updatedAt: DateTime.now(),
      ));
      added++;
    }
    if (added > 0) await save(list);
    return added;
  }

  static Future<void> remove(String id) async {
    final list = await load();
    list.removeWhere((e) => e.id == id);
    await save(list);
  }

  static Future<void> syncAccounts(List<NexusMailAccount> accounts) async {
    for (final a in accounts) {
      await upsert(Contact(
        id: 'a_${a.id}',
        name: a.name,
        email: a.email,
        notes: 'Почтовый аккаунт ${a.username}',
        source: 'account',
        updatedAt: DateTime.now(),
      ));
    }
  }

  static Future<int> merge(List<Contact> incoming) async {
    final list = await load();
    var n = 0;
    for (final c in incoming) {
      if (c.email.trim().isEmpty) continue;
      final i = list.indexWhere((e) => _k(e.email) == _k(c.email));
      if (i < 0) {
        list.add(c);
        n++;
      } else if (c.updatedAt.isAfter(list[i].updatedAt)) {
        list[i] = c.copyWith(id: list[i].id);
        n++;
      }
    }
    await save(list);
    return n;
  }

  static String encode(List<Contact> list) => jsonEncode({
        'app': 'NexusMail',
        'schema': 1,
        'type': 'contacts',
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'contacts': list.map((e) => e.toJson()).toList(),
      });

  static List<Contact> decode(String body) {
    final j = jsonDecode(body);
    final l = (j is Map ? j['contacts'] : j) as List? ?? const [];
    return l.map((e) => Contact.fromJson(Map<String, dynamic>.from(e as Map))).toList();
  }
}
