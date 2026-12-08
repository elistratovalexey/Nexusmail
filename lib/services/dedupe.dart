import 'package:enough_mail/enough_mail.dart';
import 'mail_hub.dart';

String mailSignature(MimeMessage m) {
  final acc = accountOf(m) ?? '';
  final id = m.uid ?? m.sequenceId;
  final env = m.envelope;
  final subj = (m.decodeSubject() ?? env?.subject ?? '').trim().toLowerCase();
  final from = (m.from ?? env?.from)?.isNotEmpty == true
      ? ((m.from ?? env?.from)!.first.email).toLowerCase()
      : '';
  final date = (m.decodeDate()?.millisecondsSinceEpoch ?? 0).toString();
  if (id != null) return '$acc#$id';
  return '$acc~$subj~$from~$date';
}

List<MimeMessage> dedupeMessages(List<MimeMessage> input) {
  final seen = <String>{};
  final out = <MimeMessage>[];
  for (final m in input) {
    final k = mailSignature(m);
    if (seen.add(k)) out.add(m);
  }
  return out;
}
