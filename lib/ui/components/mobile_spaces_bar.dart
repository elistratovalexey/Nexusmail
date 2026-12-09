import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/outbox_providers.dart';
import '../../providers/snooze_providers.dart';
import '../screens/accounts_screen.dart';
import '../screens/backup_screen.dart';
import '../screens/contacts_screen.dart';
import '../screens/calendar_screen.dart';
import '../screens/outbox_screen.dart';
import '../screens/rules_screen.dart';
import '../screens/settings_screen.dart';
import '../screens/snoozed_screen.dart';
import '../tb_theme.dart';

class MobileSpacesBar extends ConsumerWidget {
  const MobileSpacesBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outbox = ref.watch(outboxProvider).length;
    final snoozed = ref.watch(snoozeProvider).length;

    Widget item(IconData icon, String tip, Widget screen, {int badge = 0}) {
      return Tooltip(
        message: tip,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: () {
            Navigator.pop(context);
            Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
          },
          child: SizedBox(
            width: 46,
            height: 44,
            child: Stack(alignment: Alignment.center, children: [
              Icon(icon, size: 20, color: Tb.muted(context)),
              if (badge > 0)
                Positioned(
                  right: 6, top: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(color: Tb.danger, borderRadius: BorderRadius.circular(8)),
                    child: Text('$badge',
                        style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                  ),
                ),
            ]),
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: Tb.rail(context),
          border: Border(top: BorderSide(color: Tb.border(context))),
        ),
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            item(Icons.calendar_month_outlined, 'Календарь', const CalendarScreen()),
            item(Icons.contacts_outlined, 'Адресная книга', const ContactsScreen()),
            item(Icons.outbox_outlined, 'Исходящие', const OutboxScreen(), badge: outbox),
            item(Icons.snooze, 'Отложенные', const SnoozedScreen(), badge: snoozed),
            item(Icons.rule_folder_outlined, 'Правила', const RulesScreen()),
            item(Icons.people_outline, 'Аккаунты', const AccountsScreen()),
            item(Icons.backup_outlined, 'Резервная копия', const BackupScreen()),
            item(Icons.settings_outlined, 'Настройки', const SettingsScreen()),
          ],
        ),
      ),
    );
  }
}
