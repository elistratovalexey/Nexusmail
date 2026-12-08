import 'package:enough_mail/enough_mail.dart';
import '../../providers/mail_providers.dart';
import '../../services/mail_dates.dart';

class MailRow {
  final String? header;
  final MimeMessage? mail;
  const MailRow.header(String this.header) : mail = null;
  const MailRow.mail(MimeMessage this.mail) : header = null;
}

String groupLabel(DateTime? d) {
  if (d == null) return 'Без даты';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Сегодня';
  if (diff == 1) return 'Вчера';
  if (diff > 1 && diff < 7) return 'На этой неделе';
  return MailDates.short(d);
}

List<MailRow> buildRows(List<MimeMessage> list, bool grouped) {
  if (!grouped) return list.map((m) => MailRow.mail(m)).toList();
  final out = <MailRow>[];
  String? last;
  for (final m in list) {
    final h = groupLabel(dateOf(m));
    if (h != last) { out.add(MailRow.header(h)); last = h; }
    out.add(MailRow.mail(m));
  }
  return out;
}
