import 'package:flutter/material.dart';
import '../tb_theme.dart';

class EmptyReader extends StatelessWidget {
  const EmptyReader({super.key});

  @override
  Widget build(BuildContext context) => Container(
        color: Tb.surface(context),
        child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.mark_email_unread_outlined, size: 46, color: Tb.muted(context)),
            const SizedBox(height: 12),
            Text('Выберите сообщение', style: TextStyle(color: Tb.muted(context))),
          ]),
        ),
      );
}
