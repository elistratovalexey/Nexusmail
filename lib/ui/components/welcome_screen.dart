import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/mail_providers.dart';
import '../tb_theme.dart';
import '../screens/add_account_screen.dart';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(appVersionProvider).asData?.value ?? '';
    return Scaffold(
      backgroundColor: Tb.bg(context),
      body: Center(
        child: Container(
          width: 460,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Tb.surface(context),
            border: Border.all(color: Tb.border(context)),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(color: Tb.accent(context), borderRadius: BorderRadius.circular(8)),
              child: const Icon(Icons.mail_outline, color: Colors.white, size: 34),
            ),
            const SizedBox(height: 18),
            Text('NexusMail $v', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text('Подключите почтовый ящик, чтобы начать работу',
                textAlign: TextAlign.center, style: TextStyle(color: Tb.muted(context))),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddAccountScreen())),
              icon: const Icon(Icons.add),
              label: const Text('Добавить аккаунт'),
            ),
          ]),
        ),
      ),
    );
  }
}
