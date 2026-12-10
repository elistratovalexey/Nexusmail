class LaunchIntent {
  final String? to;
  final String? subject;
  final String? body;
  final String? screen;
  const LaunchIntent({this.to, this.subject, this.body, this.screen});

  bool get hasMail => (to ?? '').isNotEmpty || (subject ?? '').isNotEmpty || (body ?? '').isNotEmpty;

  static LaunchIntent? parse(List<String> args) {
    for (final raw in args) {
      final a = raw.trim();
      if (a.isEmpty) continue;
      if (a.toLowerCase().startsWith('mailto:')) return _mailto(a);
      if (a == '--compose') return const LaunchIntent(screen: 'compose');
      if (a == '--calendar') return const LaunchIntent(screen: 'calendar');
      if (a == '--search') return const LaunchIntent(screen: 'search');
    }
    return null;
  }

  static LaunchIntent _mailto(String url) {
    final rest = url.substring(7);
    final q = rest.indexOf('?');
    final addr = q < 0 ? rest : rest.substring(0, q);
    final params = <String, String>{};
    if (q >= 0) {
      for (final part in rest.substring(q + 1).split('&')) {
        final i = part.indexOf('=');
        if (i <= 0) continue;
        params[part.substring(0, i).toLowerCase()] = Uri.decodeComponent(part.substring(i + 1).replaceAll('+', ' '));
      }
    }
    return LaunchIntent(
      to: Uri.decodeComponent(addr),
      subject: params['subject'],
      body: params['body'],
      screen: 'compose',
    );
  }
}
