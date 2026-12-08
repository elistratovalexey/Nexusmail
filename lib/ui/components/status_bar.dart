import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/mail_providers.dart';
import '../../services/mail_hub.dart';
import '../tb_theme.dart';

class StatusBar extends ConsumerWidget {
  const StatusBar();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(messagesProvider);
    final unread = ref.watch(unreadCountProvider);
    final acc = ref.watch(currentAccountProvider);
    final hub = ref.watch(hubProvider);
    final v = ref.watch(appVersionProvider).asData?.value ?? '';
    final online = hub.anyConnected;
    return Container(
      height: 24,
      color: Tb.pane(context),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(children: [
        Icon(online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined, size: 13,
            color: online ? Tb.success : Tb.danger),
        const SizedBox(width: 6),
        Expanded(
          child: Text(online ? (acc?.email ?? 'Подключено') : 'Нет соединения',
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: Tb.muted(context))),
        ),
        Text('Загружено: ${st.items.length}', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
        const SizedBox(width: 12),
        Text('Непрочитанных: $unread', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
        const SizedBox(width: 12),
        Text('v$v', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
      ]),
    );
  }
}
