import 'package:enough_mail/enough_mail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/mail_providers.dart';
import '../../providers/snooze_providers.dart';
import '../../services/mail_hub.dart';
import '../../services/snooze_store.dart';

Future<void> snoozeMessage(BuildContext context, WidgetRef ref, MimeMessage m, {String? folder}) async {
  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1, 9);
  final pick = await showModalBottomSheet<DateTime>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Padding(padding: EdgeInsets.all(14), child: Text('Вернуть письмо в список', style: TextStyle(fontWeight: FontWeight.bold))),
        ListTile(leading: const Icon(Icons.schedule), title: const Text('Через 3 часа'),
            onTap: () => Navigator.pop(ctx, now.add(const Duration(hours: 3)))),
        ListTile(leading: const Icon(Icons.wb_twilight), title: const Text('Завтра утром, 9:00'),
            onTap: () => Navigator.pop(ctx, tomorrow)),
        ListTile(leading: const Icon(Icons.weekend_outlined), title: const Text('Через неделю'),
            onTap: () => Navigator.pop(ctx, now.add(const Duration(days: 7)))),
        ListTile(leading: const Icon(Icons.event), title: const Text('Выбрать дату и время…'),
            onTap: () async {
              final d = await showDatePicker(context: ctx, initialDate: tomorrow,
                  firstDate: now, lastDate: now.add(const Duration(days: 365)));
              if (d == null || !ctx.mounted) return;
              final t = await showTimePicker(context: ctx, initialTime: const TimeOfDay(hour: 9, minute: 0));
              if (!ctx.mounted) return;
              Navigator.pop(ctx, DateTime(d.year, d.month, d.day, t?.hour ?? 9, t?.minute ?? 0));
            }),
        const SizedBox(height: 8),
      ]),
    ),
  );
  if (pick == null) return;
  await ref.read(snoozeProvider.notifier).add(SnoozeEntry(
    key: msgKey(m),
    uid: m.uid,
    account: accountOf(m) ?? ref.read(currentAccountProvider)?.id ?? '',
    folder: folder ?? 'INBOX',
    subject: subjectOf(m),
    until: pick,
  ));
  if (ref.read(selectedMessageProvider) != null &&
      msgKey(ref.read(selectedMessageProvider)!) == msgKey(m)) {
    ref.read(selectedMessageProvider.notifier).state = null;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Отложено до ${pick.day.toString().padLeft(2, '0')}.${pick.month.toString().padLeft(2, '0')} '
          '${pick.hour.toString().padLeft(2, '0')}:${pick.minute.toString().padLeft(2, '0')}'),
      action: SnackBarAction(label: 'ОТМЕНИТЬ', onPressed: () => ref.read(snoozeProvider.notifier).remove(msgKey(m))),
    ));
  }
}
