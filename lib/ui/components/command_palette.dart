import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/calendar_providers.dart';
import '../../providers/caldav_providers.dart';
import '../../providers/mail_providers.dart';
import '../../providers/snooze_providers.dart';
import '../../services/cloud_autosync.dart';
import '../screens/accounts_screen.dart';
import '../screens/backup_screen.dart';
import '../screens/caldav_screen.dart';
import '../screens/calendar_screen.dart';
import '../screens/compose_screen.dart';
import '../screens/contacts_screen.dart';
import '../screens/diagnostics_screen.dart';
import '../screens/outbox_screen.dart';
import '../screens/rules_screen.dart';
import '../screens/search_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/shortcuts_screen.dart';
import '../screens/snoozed_screen.dart';
import '../tb_theme.dart';

class PaletteCommand {
  final String title;
  final String hint;
  final IconData icon;
  final void Function(BuildContext, WidgetRef) run;
  const PaletteCommand(this.title, this.hint, this.icon, this.run);
}

int fuzzyScore(String q, String text) {
  if (q.isEmpty) return 1;
  final t = text.toLowerCase();
  if (t.contains(q)) return 100 - t.indexOf(q);
  var i = 0, score = 0;
  for (final ch in q.codeUnits) {
    final idx = t.indexOf(String.fromCharCode(ch), i);
    if (idx < 0) return -1;
    score += 10 - (idx - i).clamp(0, 9);
    i = idx + 1;
  }
  return score;
}

List<PaletteCommand> paletteCommands() => [
      PaletteCommand('Написать письмо', 'Ctrl+N', Icons.edit_outlined,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const ComposeScreen()))),
      PaletteCommand('Получить почту', 'F5', Icons.refresh, (c, r) => r.read(messagesProvider.notifier).refresh()),
      PaletteCommand('Все входящие', 'Ctrl+1', Icons.all_inbox, (c, r) {
        r.read(unifiedProvider.notifier).state = true;
        r.read(unreadOnlyProvider.notifier).state = false;
        r.read(starredOnlyProvider.notifier).state = false;
        r.read(todayOnlyProvider.notifier).state = false;
      }),
      PaletteCommand('Непрочитанные', 'Ctrl+2', Icons.mark_email_unread_outlined, (c, r) {
        r.read(unifiedProvider.notifier).state = true;
        r.read(unreadOnlyProvider.notifier).state = true;
      }),
      PaletteCommand('Со звездой', 'Ctrl+3', Icons.star_outline, (c, r) {
        r.read(unifiedProvider.notifier).state = true;
        r.read(starredOnlyProvider.notifier).state = true;
      }),
      PaletteCommand('Сегодня', 'Ctrl+4', Icons.today_outlined, (c, r) {
        r.read(unifiedProvider.notifier).state = true;
        r.read(todayOnlyProvider.notifier).state = true;
      }),
      PaletteCommand('Поиск по письмам', 'Ctrl+Shift+F', Icons.search,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const SearchScreen()))),
      PaletteCommand('Календарь', '', Icons.calendar_month_outlined,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const CalendarScreen()))),
      PaletteCommand('Календари из почты', 'CalDAV', Icons.cloud_sync_outlined,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const CalDavScreen()))),
      PaletteCommand('Синхронизировать календари', '', Icons.event_repeat,
          (c, r) async => CalDavSync.syncAll(r)),
      PaletteCommand('Синхронизировать облако', '', Icons.cloud_upload_outlined,
          (c, r) async => CloudAutoSync.syncNow(r)),
      PaletteCommand('Адресная книга', '', Icons.contacts_outlined,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const ContactsScreen()))),
      PaletteCommand('Исходящие', '', Icons.outbox_outlined,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const OutboxScreen()))),
      PaletteCommand('Отложенные письма', '', Icons.snooze,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const SnoozedScreen()))),
      PaletteCommand('Правила', '', Icons.rule_folder_outlined,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const RulesScreen()))),
      PaletteCommand('Аккаунты', '', Icons.people_outline,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const AccountsScreen()))),
      PaletteCommand('Резервная копия', '', Icons.backup_outlined,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const BackupScreen()))),
      PaletteCommand('Диагностика', '', Icons.monitor_heart_outlined,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const DiagnosticsScreen()))),
      PaletteCommand('Настройки', '', Icons.settings_outlined,
          (c, r) => Navigator.push(c, MaterialPageRoute(builder: (_) => const SettingsScreen()))),
      PaletteCommand('Сочетания клавиш', '?', Icons.keyboard_outlined, (c, r) => showShortcuts(c)),
    ];

Future<void> showCommandPalette(BuildContext context, WidgetRef ref) async {
  final all = paletteCommands();
  await showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: .45),
    builder: (ctx) => _PaletteDialog(commands: all, parentRef: ref),
  );
}

class _PaletteDialog extends StatefulWidget {
  final List<PaletteCommand> commands;
  final WidgetRef parentRef;
  const _PaletteDialog({required this.commands, required this.parentRef});
  @override
  State<_PaletteDialog> createState() => _PaletteDialogState();
}

class _PaletteDialogState extends State<_PaletteDialog> {
  String _q = '';
  int _index = 0;
  final _focus = FocusNode();

  List<PaletteCommand> get _list {
    final q = _q.trim().toLowerCase();
    final scored = widget.commands
        .map((c) => MapEntry(c, fuzzyScore(q, '${c.title} ${c.hint}')))
        .where((e) => e.value >= 0)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return scored.map((e) => e.key).toList();
  }

  void _run(PaletteCommand c) {
    Navigator.pop(context);
    c.run(context, widget.parentRef);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (_index >= list.length) _index = list.isEmpty ? 0 : list.length - 1;
    return Dialog(
      backgroundColor: Tb.surface(context),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 60),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Tb.border(context)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 520),
        child: Column(children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [Tb.accent(context).withValues(alpha: .2), Colors.transparent]),
              border: Border(bottom: BorderSide(color: Tb.border(context))),
            ),
            child: Row(children: [
              Icon(Icons.bolt, color: Tb.accent(context), size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  focusNode: _focus,
                  autofocus: true,
                  onChanged: (v) => setState(() { _q = v; _index = 0; }),
                  onSubmitted: (_) { if (list.isNotEmpty) _run(list[_index]); },
                  decoration: const InputDecoration(
                    hintText: 'Команда или раздел…',
                    border: InputBorder.none,
                    filled: false,
                  ),
                  style: const TextStyle(fontSize: 15),
                ),
              ),
              Text('Esc', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
            ]),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(child: Text('Ничего не найдено', style: TextStyle(color: Tb.muted(context))))
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (c, i) {
                      final cmd = list[i];
                      final on = i == _index;
                      return InkWell(
                        onTap: () => _run(cmd),
                        onHover: (h) { if (h) setState(() => _index = i); },
                        child: Container(
                          color: on ? Tb.accent(context).withValues(alpha: .14) : Colors.transparent,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(children: [
                            Icon(cmd.icon, size: 17, color: on ? Tb.accent(context) : Tb.muted(context)),
                            const SizedBox(width: 12),
                            Expanded(child: Text(cmd.title, style: const TextStyle(fontSize: 13.5))),
                            if (cmd.hint.isNotEmpty)
                              Text(cmd.hint,
                                  style: TextStyle(fontSize: 11, fontFamily: 'monospace', color: Tb.muted(context))),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}
