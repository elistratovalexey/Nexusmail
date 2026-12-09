class IcsEvent {
  final String summary;
  final String location;
  final String organizer;
  final String method;
  final DateTime? start;
  final DateTime? end;
  const IcsEvent({
    required this.summary,
    required this.location,
    required this.organizer,
    required this.method,
    required this.start,
    required this.end,
  });
}

class VCardInfo {
  final String name;
  final String email;
  final String phone;
  final String org;
  const VCardInfo({required this.name, required this.email, required this.phone, required this.org});
}

class SmartExtract {
  static String? otp(String text) {
    if (text.isEmpty) return null;
    final t = text.replaceAll(RegExp(r'\s+'), ' ');
    final near = RegExp(
            r'(?:код|code|pin|otp|пароль|password|подтвержден\w*|verification)[^0-9]{0,24}(\d{4,8})',
            caseSensitive: false)
        .firstMatch(t);
    if (near != null) return near.group(1);
    final alone = RegExp(r'\b(\d{6})\b').firstMatch(t);
    return alone?.group(1);
  }

  static DateTime? _icsDate(String v) {
    final s = v.trim();
    final m = RegExp(r'^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?$').firstMatch(s);
    if (m == null) return null;
    final y = int.parse(m.group(1)!);
    final mo = int.parse(m.group(2)!);
    final d = int.parse(m.group(3)!);
    final h = int.tryParse(m.group(4) ?? '0') ?? 0;
    final mi = int.tryParse(m.group(5) ?? '0') ?? 0;
    final se = int.tryParse(m.group(6) ?? '0') ?? 0;
    return m.group(7) != null
        ? DateTime.utc(y, mo, d, h, mi, se).toLocal()
        : DateTime(y, mo, d, h, mi, se);
  }

  static Map<String, String> _props(String text, String begin, String end) {
    final unfolded = text.replaceAll(RegExp(r'\r?\n[ \t]'), '');
    final out = <String, String>{};
    var inside = false;
    for (final raw in unfolded.split(RegExp(r'\r?\n'))) {
      final line = raw.trim();
      if (line.toUpperCase() == begin) { inside = true; continue; }
      if (line.toUpperCase() == end) { inside = false; continue; }
      if (!inside) continue;
      final i = line.indexOf(':');
      if (i <= 0) continue;
      final key = line.substring(0, i).split(';').first.toUpperCase();
      out.putIfAbsent(key, () => line.substring(i + 1).trim());
    }
    return out;
  }

  static IcsEvent? ics(String text) {
    if (!text.toUpperCase().contains('BEGIN:VEVENT')) return null;
    final p = _props(text, 'BEGIN:VEVENT', 'END:VEVENT');
    final top = _props(text, 'BEGIN:VCALENDAR', 'END:VCALENDAR');
    var org = p['ORGANIZER'] ?? '';
    org = org.replaceFirst(RegExp(r'^mailto:', caseSensitive: false), '');
    return IcsEvent(
      summary: p['SUMMARY'] ?? 'Событие',
      location: p['LOCATION'] ?? '',
      organizer: org,
      method: (top['METHOD'] ?? 'REQUEST').toUpperCase(),
      start: _icsDate(p['DTSTART'] ?? ''),
      end: _icsDate(p['DTEND'] ?? ''),
    );
  }

  static VCardInfo? vcard(String text) {
    if (!text.toUpperCase().contains('BEGIN:VCARD')) return null;
    final p = _props(text, 'BEGIN:VCARD', 'END:VCARD');
    final email = (p['EMAIL'] ?? '').replaceFirst(RegExp(r'^mailto:', caseSensitive: false), '');
    return VCardInfo(
      name: p['FN'] ?? p['N'] ?? '',
      email: email,
      phone: p['TEL'] ?? '',
      org: (p['ORG'] ?? '').replaceAll(';', ' ').trim(),
    );
  }
}
