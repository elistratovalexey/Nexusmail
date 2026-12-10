import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/outbox_providers.dart';
import '../tb_theme.dart';
import '../screens/contacts_screen.dart';
import '../screens/screener_screen.dart';
import '../../providers/sender_policy_providers.dart';
import '../screens/calendar_screen.dart';
import '../screens/outbox_screen.dart';
import '../screens/snoozed_screen.dart';
import '../screens/search_screen.dart';
import '../screens/rules_screen.dart';
import '../screens/accounts_screen.dart';
import '../screens/backup_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/shortcuts_screen.dart';

class SpacesRail extends ConsumerWidget {
  const SpacesRail({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outbox = ref.watch(outboxProvider).length;
    Widget item(IconData icon, String tip, VoidCallback onTap, {bool active = false, int badge = 0}) {
      return Tooltip(
        message: tip,
        waitDuration: const Duration(milliseconds: 400),
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: 52,
            height: 46,
            margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 3),
            decoration: BoxDecoration(
              color: active ? Tb.accent(context).withValues(alpha: .16) : Colors.transparent,
              borderRadius: BorderRadius.circular(5),
              border: Border(left: BorderSide(color: active ? Tb.accent(context) : Colors.transparent, width: 3)),
            ),
            child: Stack(alignment: Alignment.center, children: [
              Icon(icon, size: 21, color: active ? Tb.accent(context) : Tb.muted(context)),
              if (badge > 0)
                Positioned(
                  right: 8, top: 7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(color: Tb.danger, borderRadius: BorderRadius.circular(8)),
                    child: Text('$badge', style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                  ),
                ),
            ]),
          ),
        ),
      );
    }

    void go(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));

    return Container(
      width: 58,
      color: Tb.rail(context),
      child: Column(children: [
        const SizedBox(height: 8),
        Container(
          width: 34, height: 34,
          decoration: BoxDecoration(color: Tb.accent(context), borderRadius: BorderRadius.circular(6)),
          child: const Icon(Icons.mail, color: Colors.white, size: 19),
        ),
        const SizedBox(height: 10),
        item(Icons.inbox_outlined, 'Почта', () {
        }, active: true),
        item(Icons.calendar_month_outlined, 'Календарь', () => go(const CalendarScreen())),
        item(Icons.person_search_outlined, 'Новые отправители', () => go(const ScreenerScreen()),
            badge: ref.watch(senderPolicyProvider).pending.length),
        item(Icons.contacts_outlined, 'Адресная книга', () => go(const ContactsScreen())),
        item(Icons.outbox_outlined, 'Исходящие', () => go(const OutboxScreen()), badge: outbox),
        item(Icons.snooze, 'Отложенные', () => go(const SnoozedScreen())),
        item(Icons.search, 'Поиск по письмам', () => go(const SearchScreen())),
        item(Icons.rule_folder_outlined, 'Правила', () => go(const RulesScreen())),
        item(Icons.people_outline, 'Аккаунты', () => go(const AccountsScreen())),
        item(Icons.backup_outlined, 'Резервная копия', () => go(const BackupScreen())),
        const Spacer(),
        item(Icons.keyboard_outlined, 'Сочетания клавиш', () => showShortcuts(context)),
        item(Icons.settings_outlined, 'Настройки', () => go(const SettingsScreen())),
        const SizedBox(height: 8),
      ]),
    );
  }
}
