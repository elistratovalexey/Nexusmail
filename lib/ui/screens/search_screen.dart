import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:enough_mail/enough_mail.dart';
import '../../providers/mail_providers.dart';
import '../../services/mail_hub.dart';
import '../../services/message_store.dart';
import 'message_view_screen.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _ctrl = TextEditingController();
  Timer? _debounce;
  List<SearchHit> _hits = const [];
  bool _busy = false;
  String _last = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _run(v));
  }

  Future<void> _run(String v) async {
    final q = v.trim();
    if (q.length < 2) {
      setState(() {
        _hits = const [];
        _last = q;
      });
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await MessageStore.search(q);
      if (!mounted) return;
      setState(() {
        _hits = res;
        _last = q;
        _busy = false;
      });
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open(SearchHit h) {
    final m = MimeMessage();
    final uid = int.tryParse(h.id);
    if (uid != null) m.uid = uid;
    if (h.account.isNotEmpty) tagAccount(m, h.account);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => MessageViewScreen(
          message: m,
          folderPath: h.folder.isEmpty ? null : h.folder,
          titleOverride: h.subject,
        ),
      ),
    );
  }

  String _accName(String id) {
    for (final a in ref.read(accountsProvider)) {
      if (a.id == id) return a.email;
    }
    return id;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Поиск по сохранённым письмам')),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _ctrl,
            autofocus: true,
            onChanged: _onChanged,
            onSubmitted: _run,
            decoration: InputDecoration(
              hintText: 'Слово из темы, отправителя или текста письма…',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _busy
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _ctrl.clear();
                        _run('');
                      },
                    ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _last.length < 2
                  ? 'Ищет по письмам, уже сохранённым на устройстве, во всех папках и аккаунтах'
                  : 'Найдено: ${_hits.length}',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: _hits.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.manage_search, size: 56, color: cs.primary),
                      const SizedBox(height: 12),
                      Text(_last.length < 2 ? 'Введите минимум 2 символа' : 'Ничего не найдено',
                          style: const TextStyle(fontSize: 16)),
                    ]),
                  ),
                )
              : ListView.separated(
                  itemCount: _hits.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final h = _hits[i];
                    final who = h.fromName.isNotEmpty ? h.fromName : h.fromEmail;
                    return ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(h.subject, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${_accName(h.account)} · ${h.folder} · $who · ${h.date}',
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, color: Colors.grey)),
                          const SizedBox(height: 2),
                          Text(h.snippet, maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                      isThreeLine: true,
                      onTap: () => _open(h),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
