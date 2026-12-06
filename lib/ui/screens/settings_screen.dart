import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/mail_providers.dart';
import '../../providers/settings_providers.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late TextEditingController _sig;

  @override
  void initState() {
    super.initState();
    _sig = TextEditingController(text: ref.read(settingsProvider).signature);
  }

  @override
  void dispose() {
    _sig.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final version = ref.watch(appVersionProvider).asData?.value ?? '';
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: const LinearGradient(
                colors: [Color(0xFF2F6BFF), Color(0xFF00C2D1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Row(children: [
              const Icon(Icons.tune, color: Colors.white, size: 32),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Параметры клиента',
                      style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  Text('NexusMail v$version', style: const TextStyle(color: Colors.white70, fontSize: 13)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.brightness_6),
                title: const Text('Тема оформления'),
                trailing: DropdownButton<ThemeMode>(
                  value: s.themeMode,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: ThemeMode.system, child: Text('Системная')),
                    DropdownMenuItem(value: ThemeMode.light, child: Text('Светлая')),
                    DropdownMenuItem(value: ThemeMode.dark, child: Text('Тёмная')),
                  ],
                  onChanged: (v) => v == null ? null : n.update(s.copyWith(themeMode: v)),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.format_list_numbered),
                title: const Text('Писем на страницу'),
                subtitle: const Text('Применится при следующей загрузке папки'),
                trailing: DropdownButton<int>(
                  value: s.pageSize,
                  underline: const SizedBox.shrink(),
                  items: const [20, 30, 50, 100].map((e) => DropdownMenuItem(value: e, child: Text('$e'))).toList(),
                  onChanged: (v) => v == null ? null : n.update(s.copyWith(pageSize: v)),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.autorenew),
                title: const Text('Проверка новых писем'),
                trailing: DropdownButton<int>(
                  value: s.pollSeconds,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 0, child: Text('Выкл')),
                    DropdownMenuItem(value: 30, child: Text('30 сек')),
                    DropdownMenuItem(value: 60, child: Text('1 мин')),
                    DropdownMenuItem(value: 300, child: Text('5 мин')),
                  ],
                  onChanged: (v) => v == null ? null : n.update(s.copyWith(pollSeconds: v)),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(children: [
              SwitchListTile(
                secondary: const Icon(Icons.swap_vert),
                title: const Text('Сначала новые'),
                subtitle: const Text('Порядок загруженных писем'),
                value: s.newestFirst,
                onChanged: (v) => n.update(s.copyWith(newestFirst: v)),
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.density_small),
                title: const Text('Компактный список'),
                subtitle: const Text('Больше писем на экране'),
                value: s.compact,
                onChanged: (v) => n.update(s.copyWith(compact: v)),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: const [
                  Icon(Icons.draw),
                  SizedBox(width: 10),
                  Text('Подпись', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 12),
                TextField(
                  controller: _sig,
                  maxLines: 4,
                  minLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'С уважением,\nАлексей',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => n.update(s.copyWith(signature: v)),
                ),
                const SizedBox(height: 8),
                const Text('Добавляется в конец новых писем, ответов и пересылок.',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
            child: const Text(
              'Список писем кэшируется на устройстве: при отсутствии сети показывается сохранённая копия. '
              'Тела писем и вложения загружаются только при открытии письма.',
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
