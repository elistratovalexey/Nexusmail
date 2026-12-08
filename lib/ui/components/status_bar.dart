import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/mail_providers.dart';
import '../../providers/progress_providers.dart';
import '../../services/mail_hub.dart';
import '../tb_theme.dart';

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

    return Container(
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
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: [accent, Tb.success]),
                ),
              ),
            ]);
          }),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(children: [
              Icon(online ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                  size: 13, color: online ? Tb.success : Tb.danger),
              const SizedBox(width: 6),
              Text(online ? (acc?.email ?? 'Подключено') : 'Нет соединения',
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: Tb.muted(context))),
              const SizedBox(width: 12),
              if (pr.busy)
                SizedBox(
                  width: 11, height: 11,
                  child: CircularProgressIndicator(strokeWidth: 1.6, color: accent),
                )
              else
                Icon(Icons.check_circle_outline, size: 12, color: Tb.success),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  pr.busy ? '$pct% · ${pr.label}' : pr.label,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11,
                      color: pr.busy ? Tb.text(context) : Tb.muted(context),
                      fontWeight: pr.busy ? FontWeight.w600 : FontWeight.normal),
                ),
              ),
              if (sync != null)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text('Обновлено ${_two(sync.hour)}:${_two(sync.minute)}',
                      style: TextStyle(fontSize: 11, color: Tb.muted(context))),
                ),
              Text('Загружено: $shown', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
              const SizedBox(width: 12),
              Text('Непрочитанных: $unread', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
              const SizedBox(width: 12),
              Text('v$v', style: TextStyle(fontSize: 11, color: Tb.muted(context))),
            ]),
          ),
        ),
      ]),
    );
  }
}
