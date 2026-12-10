import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../providers/mail_providers.dart';
import '../../providers/settings_providers.dart';
import '../../services/update_service.dart';
import '../../services/cloud_service.dart';
import '../../services/desktop_notifier.dart';
import '../../services/desktop_integration.dart';
import '../../services/message_store.dart';
import 'accounts_screen.dart';
import 'contacts_screen.dart';
import 'rules_screen.dart';
import 'outbox_screen.dart';
import 'backup_screen.dart';
import 'diagnostics_screen.dart';
import 'templates_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});
  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late TextEditingController _sig;
  late TextEditingController _cloudUrl;
  late TextEditingController _cloudUser;
  late TextEditingController _cloudPass;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    final st = ref.read(settingsProvider);
    _sig = TextEditingController(text: st.signature);
    _cloudUrl = TextEditingController(text: st.cloudUrl);
    _cloudUser = TextEditingController(text: st.cloudUser);
    _cloudPass = TextEditingController(text: st.cloudPassword);
  }

  @override
  void dispose() {
    _sig.dispose();
    _cloudUrl.dispose();
    _cloudUser.dispose();
    _cloudPass.dispose();
    super.dispose();
  }

  void _toast(String t) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _checkUpdate() async {
    setState(() => _checking = true);
    try {
      final u = await UpdateService.check();
      if (!mounted) return;
      if (!u.available) {
        _toast('Установлена актуальная версия ${u.current}');
        return;
      }
      final go = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('Доступна версия ${u.latest}'),
          content: Text('Установлена ${u.current}.\n\nФайл: ${u.assetName}\n\nСкачать? '
              'На Windows установка выполняется поверх текущей версии — '
              'аккаунты и настройки сохраняются.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Позже')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Скачать')),
          ],
        ),
      );
      if (go == true) {
        await launchUrl(Uri.parse(u.url), mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      _toast('Ошибка проверки: $e');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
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
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: const [
                  Icon(Icons.cloud_outlined),
                  SizedBox(width: 10),
                  Text('Облако аккаунтов', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 6),
                const Text(
                    'WebDAV или HTTP-каталог, например https://cloud.example.com/remote.php/dav/files/user/ '
                    'или http://home-server2/mail/. Файл nexusmail-accounts.json создаётся автоматически. '
                    'Пароли почты в облако не отправляются.',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 12),
                TextField(
                  controller: _cloudUrl,
                  decoration: const InputDecoration(labelText: 'Адрес облака (URL)', border: OutlineInputBorder()),
                  onChanged: (v) => n.update(s.copyWith(cloudUrl: v)),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _cloudUser,
                  decoration: const InputDecoration(labelText: 'Логин облака', border: OutlineInputBorder()),
                  onChanged: (v) => n.update(s.copyWith(cloudUser: v)),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _cloudPass,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Пароль облака', border: OutlineInputBorder()),
                  onChanged: (v) => n.update(s.copyWith(cloudPassword: v)),
                ),
                const SizedBox(height: 6),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Автосинхронизация'),
                  subtitle: const Text('Выгружать аккаунты при каждом изменении'),
                  value: s.cloudAuto,
                  onChanged: (v) => n.update(s.copyWith(cloudAuto: v)),
                ),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        final msg = await CloudService.test(CloudConfig(
                            url: _cloudUrl.text, user: _cloudUser.text, password: _cloudPass.text));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
                        }
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
                        }
                      }
                    },
                    icon: const Icon(Icons.network_check),
                    label: const Text('Проверить соединение'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => const AccountsScreen())),
                    icon: const Icon(Icons.people_outline),
                    label: const Text('Список аккаунтов'),
                  ),
                ]),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(children: [
              SwitchListTile(
                secondary: const Icon(Icons.palette_outlined),
                title: const Text('Цветовое выделение писем'),
                subtitle: const Text('Цвет отправителя, фон непрочитанных, оттенки звёзд и ответов'),
                value: s.colorCoding,
                onChanged: (v) => n.update(s.copyWith(colorCoding: v)),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.color_lens_outlined),
                title: const Text('Акцент интерфейса'),
                trailing: DropdownButton<int>(
                  value: s.accentSeed,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 0xFF2F6BFF, child: Text('Синий')),
                    DropdownMenuItem(value: 0xFF00A6A6, child: Text('Бирюзовый')),
                    DropdownMenuItem(value: 0xFF7C4DFF, child: Text('Фиолетовый')),
                    DropdownMenuItem(value: 0xFF2E9E5B, child: Text('Зелёный')),
                    DropdownMenuItem(value: 0xFFE8590C, child: Text('Оранжевый')),
                    DropdownMenuItem(value: 0xFFD6336C, child: Text('Розовый')),
                  ],
                  onChanged: (v) => v == null ? null : n.update(s.copyWith(accentSeed: v)),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.contacts_outlined),
                title: const Text('Адресная книга'),
                subtitle: const Text('Контакты из аккаунтов, писем и вручную, синхронизация с облаком'),
                trailing: FilledButton.tonal(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactsScreen())),
                  child: const Text('Открыть'),
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.auto_awesome_outlined),
                title: const Text('Собирать контакты из писем'),
                subtitle: const Text('Добавлять отправителей загруженных писем'),
                value: s.collectContacts,
                onChanged: (v) => n.update(s.copyWith(collectContacts: v)),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.rule_folder_outlined),
              title: const Text('Правила обработки писем'),
              subtitle: const Text('Автоотметка, звезда, перемещение и удаление новых писем'),
              trailing: FilledButton.tonal(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RulesScreen())),
                child: const Text('Открыть'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.outbox_outlined),
              title: const Text('Исходящие (очередь)'),
              subtitle: const Text('Письма, написанные без сети, уходят при подключении'),
              trailing: FilledButton.tonal(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OutboxScreen())),
                child: const Text('Открыть'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.backup_outlined),
              title: const Text('Резервная копия'),
              subtitle: const Text('Аккаунты, контакты, правила и настройки одним файлом или в облако'),
              trailing: FilledButton.tonal(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BackupScreen())),
                child: const Text('Открыть'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(children: [
              SwitchListTile(
                secondary: const Icon(Icons.visibility_off_outlined),
                title: const Text('Скрывать внешние изображения'),
                subtitle: const Text('Защита от трекеров в HTML-письмах; скрипты вырезаются всегда'),
                value: s.blockRemoteImages,
                onChanged: (v) => n.update(s.copyWith(blockRemoteImages: v)),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.bolt_outlined),
                title: const Text('Шаблоны ответов'),
                subtitle: const Text('Частые фразы для вставки в письмо'),
                trailing: FilledButton.tonal(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TemplatesScreen())),
                  child: const Text('Открыть'),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.cleaning_services_outlined),
              title: const Text('Удалять локальную копию письма'),
              subtitle: const Text('При удалении письма стираются его текст и вложения с устройства'),
              value: s.purgeCacheOnDelete,
              onChanged: (v) => n.update(s.copyWith(purgeCacheOnDelete: v)),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(children: [
              SwitchListTile(
                secondary: const Icon(Icons.notifications_active_outlined),
                title: const Text('Уведомления о новых письмах'),
                subtitle: const Text('Системные уведомления на Linux, Windows и macOS'),
                value: s.notifyNewMail,
                onChanged: (v) => n.update(s.copyWith(notifyNewMail: v)),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.science_outlined),
                title: const Text('Проверить уведомление'),
                subtitle: Text(DesktopNotifier.supported ? 'Отправить тестовое сообщение' : 'На этой платформе не поддерживается'),
                trailing: FilledButton.tonal(
                  onPressed: DesktopNotifier.supported
                      ? () async {
                          final ok = await DesktopNotifier.send('NexusMail', 'Тестовое уведомление работает');
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                                content: Text(ok ? 'Уведомление отправлено' : 'Система не показала уведомление')));
                          }
                        }
                      : null,
                  child: const Text('Тест'),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.html),
              title: const Text('Показывать письма как HTML'),
              subtitle: const Text('Выключите, если тело письма отображается пустым — останется текст'),
              value: s.renderHtml,
              onChanged: (v) => n.update(s.copyWith(renderHtml: v)),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.notifications_none),
                title: const Text('Разрешить уведомления Android'),
                subtitle: const Text('Запрос системного разрешения и создание канала «Новые письма»'),
                trailing: FilledButton.tonal(
                  onPressed: () async {
                    await DesktopNotifier.androidRequest();
                    final on = await DesktopNotifier.androidEnabled();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(on ? 'Уведомления разрешены' : 'Разрешение не выдано — откройте системные настройки')));
                    }
                  },
                  child: const Text('Запросить'),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.settings_applications_outlined),
                title: const Text('Системные настройки уведомлений'),
                onTap: () => DesktopNotifier.androidSettings(),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.monitor_heart_outlined),
              title: const Text('Диагностика и журнал'),
              subtitle: const Text('События подключения, синхронизации и ошибки; отчёт для поддержки'),
              trailing: FilledButton.tonal(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DiagnosticsScreen())),
                child: const Text('Открыть'),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.verified_user_outlined),
              title: const Text('Доверять контактам'),
              subtitle: const Text('Показывать картинки в письмах от адресатов из адресной книги'),
              value: s.trustContactsImages,
              onChanged: (v) => n.update(s.copyWith(trustContactsImages: v)),
            ),
          ),
          const SizedBox(height: 16),
          if (Platform.isLinux)
            Card(
              child: FutureBuilder<bool>(
                future: File('${Platform.environment['HOME']}/.config/autostart/com.nexusmail.nexusmail.desktop').exists(),
                builder: (ctx, snap) => SwitchListTile(
                  secondary: const Icon(Icons.login_outlined),
                  title: const Text('Автозапуск при входе'),
                  subtitle: const Text('NexusMail стартует вместе с сеансом Ubuntu'),
                  value: snap.data ?? false,
                  onChanged: (v) async {
                    final home = Platform.environment['HOME'] ?? '';
                    final f = File('$home/.config/autostart/com.nexusmail.nexusmail.desktop');
                    if (v) {
                      await f.parent.create(recursive: true);
                      await f.writeAsString('[Desktop Entry]\nType=Application\nName=NexusMail\n'
                          'Exec=${Platform.resolvedExecutable}\nIcon=nexusmail\nTerminal=false\n'
                          'X-GNOME-Autostart-enabled=true\n');
                    } else if (await f.exists()) {
                      await f.delete();
                    }
                    if (ctx.mounted) setState(() {});
                  },
                ),
              ),
            ),
          const SizedBox(height: 16),
          if (DesktopIntegration.supported)
            Card(
              child: FutureBuilder<List<bool>>(
                future: Future.wait([
                  DesktopIntegration.isInstalled(),
                  DesktopIntegration.isPinned(),
                  DesktopIntegration.autostartEnabled(),
                ]),
                builder: (ctx, snap) {
                  final installed = snap.data?[0] ?? false;
                  final pinned = snap.data?[1] ?? false;
                  final auto = snap.data?[2] ?? false;
                  return Column(children: [
                    ListTile(
                      leading: const Icon(Icons.desktop_windows_outlined),
                      title: const Text('Интеграция с Ubuntu'),
                      subtitle: Text(installed
                          ? 'Запись приложения установлена — можно закрепить в доке'
                          : 'Запись не установлена: док показывает com.nexusmail.nexusmail'),
                      trailing: FilledButton.tonal(
                        onPressed: () async {
                          await DesktopIntegration.install();
                          if (ctx.mounted) {
                            setState(() {});
                            ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(content: Text('Запись приложения обновлена')));
                          }
                        },
                        child: Text(installed ? 'Обновить' : 'Установить'),
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.push_pin_outlined),
                      title: const Text('Закрепить в доке'),
                      subtitle: const Text('Добавить NexusMail в избранное GNOME'),
                      value: pinned,
                      onChanged: (v) async {
                        await DesktopIntegration.install();
                        await DesktopIntegration.setPinned(v);
                        if (ctx.mounted) setState(() {});
                      },
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.login_outlined),
                      title: const Text('Автозапуск при входе'),
                      value: auto,
                      onChanged: (v) async {
                        await DesktopIntegration.setAutostart(v);
                        if (ctx.mounted) setState(() {});
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.link_off),
                      title: const Text('Убрать из системы'),
                      subtitle: const Text('Удалить запись меню, автозапуск и закрепление'),
                      onTap: () async {
                        await DesktopIntegration.uninstall();
                        if (ctx.mounted) setState(() {});
                      },
                    ),
                  ]);
                },
              ),
            ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.system_update),
              title: const Text('Обновление приложения'),
              subtitle: const Text('Проверить последний релиз на GitHub'),
              trailing: _checking
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : FilledButton(onPressed: _checkUpdate, child: const Text('Проверить')),
            ),
          ),
          const SizedBox(height: 16),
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
                leading: const Icon(Icons.chrome_reader_mode),
                title: const Text('Тема области чтения'),
                subtitle: const Text('Отдельно от темы приложения'),
                trailing: DropdownButton<ThemeMode>(
                  value: s.readerThemeMode,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: ThemeMode.system, child: Text('Как в приложении')),
                    DropdownMenuItem(value: ThemeMode.light, child: Text('Светлая')),
                    DropdownMenuItem(value: ThemeMode.dark, child: Text('Тёмная')),
                  ],
                  onChanged: (v) => v == null ? null : n.update(s.copyWith(readerThemeMode: v)),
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
                leading: const Icon(Icons.sort),
                title: const Text('Сортировать по'),
                trailing: DropdownButton<String>(
                  value: s.sortField,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 'date', child: Text('Дате')),
                    DropdownMenuItem(value: 'sender', child: Text('Отправителю')),
                    DropdownMenuItem(value: 'subject', child: Text('Теме')),
                  ],
                  onChanged: (v) => v == null ? null : n.update(s.copyWith(sortField: v)),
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
                title: Text(s.sortField == 'date' ? 'Сначала новые' : 'Обратный порядок'),
                subtitle: const Text('Направление сортировки'),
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
                  decoration: const InputDecoration(hintText: 'С уважением,\nАлексей', border: OutlineInputBorder()),
                  onChanged: (v) => n.update(s.copyWith(signature: v)),
                ),
                const SizedBox(height: 8),
                const Text('Добавляется в конец новых писем, ответов и пересылок.',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
              ]),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: const [
                  Icon(Icons.storage_outlined),
                  SizedBox(width: 10),
                  Text('Кэш писем и вложений', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 6),
                const Text(
                    'Текст писем и вложения сохраняются на устройстве навсегда и повторно не скачиваются. '
                    'Письма открываются даже без сети.',
                    style: TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 10),
                FutureBuilder<Map<String, int>>(
                  future: MessageStore.stats(),
                  builder: (ctx, snap) {
                    final d = snap.data ?? const {'count': 0, 'bytes': 0};
                    final mb = (d['bytes']! / 1048576).toStringAsFixed(1);
                    return Text('Писем сохранено: ${d['count']} · объём: $mb МБ',
                        style: const TextStyle(fontSize: 13));
                  },
                ),
                const SizedBox(height: 10),
                Wrap(spacing: 8, children: [
                  OutlinedButton.icon(
                    onPressed: () => setState(() {}),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Пересчитать'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Очистить кэш?'),
                          content: const Text('Сохранённые тексты писем и вложения будут удалены с устройства.'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Отмена')),
                            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Очистить')),
                          ],
                        ),
                      );
                      if (ok != true) return;
                      await MessageStore.clearAll();
                      if (context.mounted) {
                        setState(() {});
                        ScaffoldMessenger.of(context)
                            .showSnackBar(const SnackBar(content: Text('Кэш очищен')));
                      }
                    },
                    icon: const Icon(Icons.delete_sweep_outlined),
                    label: const Text('Очистить кэш'),
                  ),
                ]),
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
