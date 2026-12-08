class MailDates {
  static String two(int v) => v.toString().padLeft(2, '0');

  /// 07-12-26
  static String short(DateTime d) => '${two(d.day)}-${two(d.month)}-${two(d.year % 100)}';

  /// 07-12-26 17:16
  static String full(DateTime d) => '${short(d)} ${two(d.hour)}:${two(d.minute)}';

  static DateTime? parseAny(String s) {
    final t = s.trim();
    if (t.isEmpty) return null;
    final iso = DateTime.tryParse(t);
    if (iso != null) return iso;
    final m = RegExp(r'^(\d{2})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?').firstMatch(t);
    if (m != null) {
      return DateTime(
        2000 + int.parse(m.group(3)!),
        int.parse(m.group(2)!),
        int.parse(m.group(1)!),
        int.tryParse(m.group(4) ?? '0') ?? 0,
        int.tryParse(m.group(5) ?? '0') ?? 0,
      );
    }
    return null;
  }

  static String fmt(String s) {
    final d = parseAny(s);
    return d == null ? s : full(d);
  }
}
