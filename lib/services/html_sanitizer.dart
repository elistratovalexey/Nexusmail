class HtmlSanitizer {
  static bool hasRemoteImages(String html) {
    final h = html.toLowerCase();
    return h.contains('<img') &&
        (h.contains('http://') || h.contains('https://') || h.contains('cid:'));
  }

  static String strip(String html, {required bool blockRemote}) {
    var h = html;
    h = h.replaceAll(RegExp(r'<script[\s\S]*?</script>', caseSensitive: false), '');
    h = h.replaceAll(RegExp(r'<iframe[\s\S]*?</iframe>', caseSensitive: false), '');
    h = h.replaceAll(RegExp(r'<object[\s\S]*?</object>', caseSensitive: false), '');
    h = h.replaceAll(RegExp(r'<embed[^>]*>', caseSensitive: false), '');
    h = h.replaceAll(RegExp(r'<meta[^>]*http-equiv[^>]*>', caseSensitive: false), '');
    h = h.replaceAll(RegExp(r'''\son\w+\s*=\s*"[^"]*"''', caseSensitive: false), '');
    h = h.replaceAll(RegExp(r"""\son\w+\s*=\s*'[^']*'""", caseSensitive: false), '');
    h = h.replaceAll(RegExp(r'javascript:', caseSensitive: false), '');
    if (blockRemote) {
      h = h.replaceAll(
          RegExp(r'<img[^>]*>', caseSensitive: false), '<span>[изображение скрыто]</span>');
      h = h.replaceAll(RegExp(r'<link[^>]*>', caseSensitive: false), '');
      h = h.replaceAll(RegExp(r'''background\s*=\s*"[^"]*"''', caseSensitive: false), '');
      h = h.replaceAll(RegExp(r'url\([^)]*\)', caseSensitive: false), 'none');
    }
    return h;
  }
}
