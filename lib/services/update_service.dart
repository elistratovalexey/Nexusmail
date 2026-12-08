import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

class UpdateInfo {
  final String current;
  final String latest;
  final String url;
  final String assetName;
  final String notes;
  final bool available;

  const UpdateInfo({
    required this.current,
    required this.latest,
    required this.url,
    required this.assetName,
    required this.notes,
    required this.available,
  });
}

class UpdateService {
  static const _api = 'https://api.github.com/repos/elistratovalexey/Nexusmail/releases/latest';

  static int _cmp(String a, String b) {
    final pa = a.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    final pb = b.split('.').map((e) => int.tryParse(e) ?? 0).toList();
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x > y ? 1 : -1;
    }
    return 0;
  }

  static List<String> get _preferred {
    if (Platform.isAndroid) return ['.apk'];
    if (Platform.isWindows) return ['setup', '.exe', '.zip'];
    if (Platform.isLinux) return ['.deb', '.tar.gz', '.appimage'];
    if (Platform.isMacOS) return ['.dmg', '.zip'];
    return ['.zip'];
  }

  static Future<UpdateInfo> check() async {
    final info = await PackageInfo.fromPlatform();
    final res = await http.get(
      Uri.parse(_api),
      headers: {'Accept': 'application/vnd.github+json', 'User-Agent': 'NexusMail'},
    ).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw Exception('GitHub ответил ${res.statusCode}');
    final j = jsonDecode(res.body) as Map<String, dynamic>;
    final tag = (j['tag_name'] ?? '').toString().replaceFirst(RegExp(r'^v'), '');
    final page = (j['html_url'] ?? 'https://github.com/elistratovalexey/Nexusmail/releases').toString();
    final assets = ((j['assets'] as List?) ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    String url = page;
    String name = 'страница релиза';
    for (final pref in _preferred) {
      bool hit = false;
      for (final a in assets) {
        final n = (a['name'] ?? '').toString().toLowerCase();
        if (n.contains(pref)) {
          url = (a['browser_download_url'] ?? page).toString();
          name = (a['name'] ?? '').toString();
          hit = true;
          break;
        }
      }
      if (hit) break;
    }

    return UpdateInfo(
      current: info.version,
      latest: tag,
      url: url,
      assetName: name,
      notes: (j['body'] ?? '').toString(),
      available: tag.isNotEmpty && _cmp(tag, info.version) > 0,
    );
  }
}
