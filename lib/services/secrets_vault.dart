import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:pointycastle/export.dart';
import '../models/account.dart';

class SecretsVault {
  static const _iter = 120000;

  static Uint8List _rand(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
  }

  static Uint8List _key(String pass, Uint8List salt) {
    final d = KeyDerivator('SHA-256/HMAC/PBKDF2')
      ..init(Pbkdf2Parameters(salt, _iter, 32));
    return d.process(Uint8List.fromList(utf8.encode(pass)));
  }

  static String encrypt(List<NexusMailAccount> accounts, String pass) {
    final salt = _rand(16);
    final nonce = _rand(12);
    final key = _key(pass, salt);
    final plain = Uint8List.fromList(utf8.encode(jsonEncode({
      'app': 'NexusMail',
      'type': 'secrets',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'accounts': accounts.map((a) => {'email': a.email, 'username': a.username, 'password': a.password}).toList(),
    })));
    final c = GCMBlockCipher(AESEngine())
      ..init(true, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
    final enc = c.process(plain);
    return jsonEncode({
      'app': 'NexusMail', 'type': 'secrets', 'v': 1,
      'kdf': 'PBKDF2-SHA256', 'iter': _iter,
      'salt': base64.encode(salt), 'nonce': base64.encode(nonce), 'data': base64.encode(enc),
    });
  }

  static List<Map<String, String>> decrypt(String body, String pass) {
    final j = jsonDecode(body) as Map;
    if (j['type'] != 'secrets') throw Exception('Это не файл паролей NexusMail');
    final salt = base64.decode(j['salt'] as String);
    final nonce = base64.decode(j['nonce'] as String);
    final data = base64.decode(j['data'] as String);
    final key = _key(pass, salt);
    final c = GCMBlockCipher(AESEngine())
      ..init(false, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)));
    final plain = utf8.decode(c.process(data));
    final m = jsonDecode(plain) as Map;
    return ((m['accounts'] as List?) ?? const [])
        .map((e) => Map<String, String>.from(
            (e as Map).map((k, v) => MapEntry('$k', '$v'))))
        .toList();
  }
}
