import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/mail_providers.dart';
import '../../providers/progress_providers.dart';
import '../tb_theme.dart';
import '../screens/diagnostics_screen.dart';

class StatusBar extends ConsumerWidget {
  const StatusBar({super.key});

  String _two(int v) => v.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(messagesProvider);
    final unread = ref.watch(unreadCountProvider);
    final acc = ref.watch(currentAccountProvider);
    final online = ref.watch(hubProvider).anyConnected;
    final v = ref.watch(appVersionProvider).asData?.value ?? '';
    final pr = ref.watch(progressProvider);
    final sync = ref.watch(lastSyncProvider);
    final shown = st.items.isEmpty ? st.cached.length : st.items.length;
    final pct = (pr.value * 100).round().clamp(0, 100);
    final accent = Tb.accent(context);
    final compact = MediaQuery.of(context).size.width < 760;

    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const DiagnosticsScreen())),
      child: SafeArea(
      top: false,
      left: false,
      right: false,
      child: Container(
        height: 28,
        decoration: BoxDecoration(
          color: Tb.pane(context),
          border: Border(top: BorderSide(color: Tb.border(context))),
        ),
        child: Column(children: [
          SizedBox(
            height: 3,
            child: LayoutBuilder(builder: (ctx, c) {
              return Stack(children: [
                Container(color: Tb.border(context).withValues(alpha: .45)),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOut,
                  width: c.maxWidth * pr.value,
                  decoration: BoxDecoration(gradient: LinearGradient(colors: [accent, Tb.success])),
                ),
              ]);
            }),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(children: [
                Icon(online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                    size: 13, color: online ? Tb.success : Tb.danger),
                if (!compact) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    flex: 2,
                    child: Text(online ? (acc?.email ?? 'Подключено') : 'Нет соединения',
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                  ),
                ],
                const SizedBox(width: 8),
                if (pr.busy)
                  SizedBox(width: 11, height: 11, child: CircularProgressIndicator(strokeWidth: 1.6, color: accent))
                else
                  Icon(Icons.check_circle_outline, size: 12, color: Tb.success),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    pr.busy ? '$pct% · ${pr.label}' : (compact ? 'Готово' : pr.label),
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 11,
                        color: pr.busy ? Tb.text(context) : Tb.muted(context),
                        fontWeight: pr.busy ? FontWeight.w600 : FontWeight.normal),
                  ),
                ),
                if (!compact && sync != null) ...[
                  const SizedBox(width: 10),
                  Text('Обновлено ${_two(sync.hour)}:${_two(sync.minute)}',
                      style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                ],
                const SizedBox(width: 10),
                Icon(Icons.mail_outline, size: 12, color: Tb.muted(context)),
                const SizedBox(width: 3),
                Text(compact ? '$shown' : 'Загружено: $shown',
                    style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                const SizedBox(width: 8),
                Icon(Icons.mark_email_unread_outlined, size: 12, color: Tb.muted(context)),
                const SizedBox(width: 3),
                Text(compact ? '$unread' : 'Непрочитанных: $unread',
                    style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                if (!compact) ...[
                  const SizedBox(width: 10),
                  Text('v$v', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                ],
              ]),
            ),
          ),
        ]),
      ),
    ),
    );
  }
}
