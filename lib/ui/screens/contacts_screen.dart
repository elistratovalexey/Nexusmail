import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/contact.dart';
import '../../providers/contacts_providers.dart';
import '../../providers/settings_providers.dart';
import '../../services/cloud_service.dart';
import '../../services/contacts_store.dart';
import 'compose_screen.dart';
import 'contact_edit_screen.dart';
import 'settings_screen.dart';

class ContactsScreen extends ConsumerStatefulWidget {
  const ContactsScreen({super.key});
  @override
  ConsumerState<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends ConsumerState<ContactsScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(contactsProvider.notifier).reload());
  }

  CloudConfig get _cfg {
    final s = ref.read(settingsProvider);
    return CloudConfig(url: s.cloudUrl, user: s.cloudUser, password: s.cloudPassword);
  }

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _upload() async {
    setState(() => _busy = true);
    try {
      await CloudService.putJson(_cfg, ContactsStore.cloudFile, ContactsStore.encode(ref.read(contactsProvider)));
      _toast('Адресная книга выгружена в облако');
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final body = await CloudService.getJson(_cfg, ContactsStore.cloudFile);
      if (body == null) {
        _toast('В облаке книги пока нет');
      } else {
        final n = await ref.read(contactsProvider.notifier).merge(ContactsStore.decode(body));
        _toast('Обновлено записей: $n');
      }
    } catch (e) {
      _toast('Ошибка: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Contact c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить контакт?'),
        content: Text(c.display),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Удалить')),
        ],
      ),
    );
    if (ok != true) return;
    await ref.read(contactsProvider.notifier).remove(c.id);
    _toast('Контакт удалён');
  }

  String _src(String s) => s == 'account' ? 'аккаунт' : (s == 'mail' ? 'из писем' : 'вручную');

  Color _color(String seed) {
    const pal = <Color>[
      Color(0xFF2F6BFF), Color(0xFF00A6A6), Color(0xFF7C4DFF), Color(0xFF2E9E5B),
      Color(0xFFE8590C), Color(0xFFD6336C), Color(0xFF0EA5E9), Color(0xFFB45309),
    ];
    var h = 0;
    for (final c in seed.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return pal[h % pal.length];
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(filteredContactsProvider);
    final total = ref.watch(contactsProvider).length;
    final s = ref.watch(settingsProvider);
    final cs = Theme.of(context).colorScheme;

    final rows = <Widget>[];
    String? last;
    for (final c in list) {
      final letter = c.initial;
      if (letter != last) {
        last = letter;
        rows.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Text(letter, style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: cs.primary)),
        ));
      }
      rows.add(ListTile(
        leading: CircleAvatar(backgroundColor: _color(c.email), child: Text(c.initial, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
        title: Text(c.display, overflow: TextOverflow.ellipsis),
        subtitle: Text('${c.email}${c.company.isEmpty ? "" : " · ${c.company}"}', overflow: TextOverflow.ellipsis),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Chip(label: Text(_src(c.source), style: const TextStyle(fontSize: 10)), visualDensity: VisualDensity.compact),
          IconButton(
            tooltip: 'Написать',
            icon: const Icon(Icons.mail_outline),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ComposeScreen(initialTo: c.email))),
          ),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'edit') {
                Navigator.push(context, MaterialPageRoute(builder: (_) => ContactEditScreen(contact: c)));
              }
              if (v == 'copy') {
                Clipboard.setData(ClipboardData(text: c.email));
                _toast('Email скопирован');
              }
              if (v == 'del') _delete(c);
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'edit', child: Text('Изменить')),
              PopupMenuItem(value: 'copy', child: Text('Копировать email')),
              PopupMenuItem(value: 'del', child: Text('Удалить')),
            ],
          ),
        ]),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ContactEditScreen(contact: c))),
      ));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Адресная книга · $total'),
        actions: [
          IconButton(
            tooltip: 'Настройки облака',
            icon: const Icon(Icons.settings),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactEditScreen())),
        icon: const Icon(Icons.person_add),
        label: const Text('Контакт'),
      ),
      body: Column(children: [
        Container(
          width: double.infinity,
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(colors: [Color(0xFF2F6BFF), Color(0xFF00C2D1)]),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(s.cloudUrl.trim().isEmpty ? 'Облако не настроено' : s.cloudUrl,
                style: const TextStyle(color: Colors.white, fontSize: 12), overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text('Файл ${ContactsStore.cloudFile} рядом с базой аккаунтов · автосинхронизация ${s.cloudAuto ? "вкл" : "выкл"}',
                style: const TextStyle(color: Colors.white70, fontSize: 11)),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              FilledButton.tonalIcon(
                onPressed: (_busy || s.cloudUrl.trim().isEmpty) ? null : _upload,
                icon: const Icon(Icons.cloud_upload),
                label: const Text('Выгрузить'),
              ),
              FilledButton.tonalIcon(
                onPressed: (_busy || s.cloudUrl.trim().isEmpty) ? null : _download,
                icon: const Icon(Icons.cloud_download),
                label: const Text('Загрузить'),
              ),
              OutlinedButton.icon(
                onPressed: list.isEmpty ? null : () => Share.share(ContactsStore.encode(list)),
                icon: const Icon(Icons.ios_share),
                label: const Text('JSON'),
              ),
            ]),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            decoration: InputDecoration(
              hintText: 'Поиск по имени, email, организации...',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
            ),
            onChanged: (v) => ref.read(contactQueryProvider.notifier).state = v,
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: list.isEmpty
              ? const Center(child: Text('Контактов пока нет'))
              : ListView(children: rows),
        ),
      ]),
    );
  }
}
