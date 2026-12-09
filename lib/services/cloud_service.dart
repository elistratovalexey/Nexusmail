import 'dart:io';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/account.dart';

class CloudConfig {
  final String url;
  final String user;
  final String password;
  const CloudConfig({required this.url, this.user = '', this.password = ''});
  bool get isConfigured => url.trim().isNotEmpty;
}

class CloudService {
  static const fileName = 'nexusmail-accounts.json';

  static Uri resolve(String raw) {
    var u = raw.trim();
    if (!u.startsWith('http://') && !u.startsWith('https://')) u = 'https://$u';
    if (u.toLowerCase().endsWith('.json')) return Uri.parse(u);
    if (!u.endsWith('/')) u = '$u/';
    return Uri.parse('$u$fileName');
  }

  static Map<String, String> _headers(CloudConfig c) {
    final h = <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
      'User-Agent': 'NexusMail',
    };
    if (c.user.isNotEmpty) {
      h['Authorization'] = 'Basic ${base64Encode(utf8.encode('${c.user}:${c.password}'))}';
    }
    return h;
  }

  static String encode(List<NexusMailAccount> accounts) => jsonEncode({
        'app': 'NexusMail',
        'schema': 1,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'note': 'Пароли почтовых аккаунтов не передаются и не хранятся в облаке.',
        'accounts': accounts.map((a) {
          final m = a.toCloudJson();
          final p = a.signatureImage;
          m['signatureImage'] = (p.isNotEmpty && File(p).existsSync())
              ? 'nexusmail-signatures/${a.id}.${p.split('.').last.toLowerCase()}'
              : '';
          return m;
        }).toList(),
      });

  static Future<void> upload(CloudConfig c, List<NexusMailAccount> accounts) async {
    if (!c.isConfigured) throw Exception('Облако не настроено');
    final res = await http
        .put(resolve(c.url), headers: _headers(c), body: utf8.encode(encode(accounts)))
        .timeout(const Duration(seconds: 25));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Облако ответило ${res.statusCode}');
    }
  }

  static Future<List<NexusMailAccount>> download(CloudConfig c) async {
    if (!c.isConfigured) throw Exception('Облако не настроено');
    final res = await http
        .get(resolve(c.url), headers: _headers(c))
        .timeout(const Duration(seconds: 25));
    if (res.statusCode == 404) return [];
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Облако ответило ${res.statusCode}');
    }
    final j = jsonDecode(utf8.decode(res.bodyBytes));
    final list = (j is Map ? j['accounts'] : j) as List? ?? const [];
    return list
        .map((e) => NexusMailAccount.fromCloudJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }


  static Future<void> _mkcol(CloudConfig c, Uri dir) async {
    try {
      final req = http.Request('MKCOL', dir)..headers.addAll(_headers(c));
      await http.Response.fromStream(await req.send()).timeout(const Duration(seconds: 20));
    } catch (_) {}
  }

  static Future<void> putBytes(CloudConfig c, String name, List<int> bytes) async {
    if (!c.isConfigured) throw Exception('Облако не настроено');
    final uri = resolveFile(c.url, name);
    if (name.contains('/')) {
      final parent = uri.replace(path: uri.path.substring(0, uri.path.lastIndexOf('/') + 1));
      await _mkcol(c, parent);
    }
    final h = _headers(c)..['Content-Type'] = 'application/octet-stream';
    final res = await http.put(uri, headers: h, body: bytes).timeout(const Duration(seconds: 60));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Облако ответило ${res.statusCode} при загрузке $name');
    }
  }

  static Future<List<int>?> getBytes(CloudConfig c, String name) async {
    if (!c.isConfigured) throw Exception('Облако не настроено');
    final res = await http.get(resolveFile(c.url, name), headers: _headers(c))
        .timeout(const Duration(seconds: 60));
    if (res.statusCode == 404) return null;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Облако ответило ${res.statusCode}');
    }
    return res.bodyBytes;
  }

  static Future<String> test(CloudConfig c) async {
    if (!c.isConfigured) throw Exception('Укажите адрес облака');
    final uri = resolve(c.url);
    final res = await http.get(uri, headers: _headers(c)).timeout(const Duration(seconds: 20));
    if (res.statusCode == 404) return 'Файл ещё не создан — путь доступен: $uri';
    if (res.statusCode >= 200 && res.statusCode < 300) return 'Соединение успешно: $uri';
    throw Exception('HTTP ${res.statusCode} для $uri');
  }

  static Uri resolveFile(String raw, String name) {
    var u = raw.trim();
    if (!u.startsWith('http://') && !u.startsWith('https://')) u = 'https://$u';
    if (u.toLowerCase().endsWith('.json')) {
      final i = u.lastIndexOf('/');
      u = i >= 0 ? u.substring(0, i + 1) : '';
    }
    if (!u.endsWith('/')) u = '$u/';
    return Uri.parse('$u$name');
  }

  static Future<void> putJson(CloudConfig c, String name, String body) async {
    if (!c.isConfigured) throw Exception('Облако не настроено');
    final res = await http
        .put(resolveFile(c.url, name), headers: _headers(c), body: utf8.encode(body))
        .timeout(const Duration(seconds: 25));
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Облако ответило ${res.statusCode}');
    }
  }

  static Future<String?> getJson(CloudConfig c, String name) async {
    if (!c.isConfigured) throw Exception('Облако не настроено');
    final res = await http
        .get(resolveFile(c.url, name), headers: _headers(c))
        .timeout(const Duration(seconds: 25));
    if (res.statusCode == 404) return null;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('Облако ответило ${res.statusCode}');
    }
    return utf8.decode(res.bodyBytes);
  }
}
