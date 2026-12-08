import 'package:enough_mail/enough_mail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/snooze_providers.dart';
import '../../services/mail_dates.dart';
import '../../services/mail_hub.dart';
import '../tb_theme.dart';
import 'message_view_screen.dart';

class SnoozedScreen extends ConsumerWidget {
  const SnoozedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(snoozeProvider);
    return Scaffold(
      appBar: AppBar(title: Text('Отложенные · ${list.length}')),
      body: list.isEmpty
          ? Center(child: Text('Отложенных писем нет', style: TextStyle(color: Tb.muted(context))))
          : ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (ctx, i) {
                final e = list[i];
                return ListTile(
                  leading: const Icon(Icons.snooze),
                  title: Text(e.subject, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('Вернётся ${MailDates.full(e.until)} · ${e.folder}'),
                  trailing: Wrap(spacing: 4, children: [
                    IconButton(
                      tooltip: 'Вернуть сейчас',
                      icon: const Icon(Icons.unarchive_outlined),
                      onPressed: () => ref.read(snoozeProvider.notifier).remove(e.key),
                    ),
                    IconButton(
                      tooltip: 'Открыть',
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () {
                        final m = MimeMessage();
                        m.uid = e.uid;
                        if (e.account.isNotEmpty) tagAccount(m, e.account);
                        Navigator.push(context, MaterialPageRoute(builder: (_) => MessageViewScreen(
                          message: m, folderPath: e.folder, titleOverride: e.subject)));
                      },
                    ),
                  ]),
                );
              },
            ),
    );
  }
}
