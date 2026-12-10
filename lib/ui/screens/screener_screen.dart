import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/sender_policy_providers.dart';
import '../../providers/settings_providers.dart';
import '../tb_theme.dart';

class ScreenerScreen extends ConsumerWidget {
  const ScreenerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final policy = ref.watch(senderPolicyProvider);
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final pending = policy.pending.toList()..sort();

    return Scaffold(
      appBar: AppBar(title: Text('Новые отправители · ${pending.length}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Проверять новых отправителей'),
            subtitle: const Text('Письма незнакомых адресов ждут решения и не показываются во входящих'),
            value: s.screenNewSenders,
            onChanged: (v) => n.update(s.copyWith(screenNewSenders: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Уведомлять только о VIP'),
            subtitle: const Text('Тихий режим для всех, кроме важных отправителей'),
            value: s.notifyVipOnly,
            onChanged: (v) => n.update(s.copyWith(notifyVipOnly: v)),
          ),
          const Divider(height: 24),
          if (pending.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Center(child: Text('Новых отправителей нет', style: TextStyle(color: Tb.muted(context)))),
            ),
          ...pending.map((e) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.person_search_outlined),
                  title: Text(e, overflow: TextOverflow.ellipsis),
                  trailing: Wrap(spacing: 6, children: [
                    IconButton(
                      tooltip: 'Разрешить',
                      icon: Icon(Icons.check_circle_outline, color: Tb.success),
                      onPressed: () => ref.read(senderPolicyProvider.notifier).allow(e),
                    ),
                    IconButton(
                      tooltip: 'VIP',
                      icon: const Icon(Icons.workspace_premium_outlined, color: Tb.star),
                      onPressed: () => ref.read(senderPolicyProvider.notifier).vip(e, true),
                    ),
                    IconButton(
                      tooltip: 'Заблокировать',
                      icon: Icon(Icons.block, color: Tb.danger),
                      onPressed: () => ref.read(senderPolicyProvider.notifier).block(e),
                    ),
                  ]),
                ),
              )),
          if (policy.vip.isNotEmpty) ...[
            const Divider(height: 24),
            Text('VIP · ${policy.vip.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
            ...policy.vip.map((e) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.workspace_premium, size: 18, color: Tb.star),
                  title: Text(e),
                  trailing: IconButton(
                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                    onPressed: () => ref.read(senderPolicyProvider.notifier).vip(e, false),
                  ),
                )),
          ],
          if (policy.blocked.isNotEmpty) ...[
            const Divider(height: 24),
            Text('Заблокированы · ${policy.blocked.length}', style: const TextStyle(fontWeight: FontWeight.bold)),
            ...policy.blocked.map((e) => ListTile(
                  dense: true,
                  leading: Icon(Icons.block, size: 18, color: Tb.danger),
                  title: Text(e),
                  trailing: IconButton(
                    icon: const Icon(Icons.undo, size: 18),
                    onPressed: () => ref.read(senderPolicyProvider.notifier).allow(e),
                  ),
                )),
          ],
        ],
      ),
    );
  }
}
