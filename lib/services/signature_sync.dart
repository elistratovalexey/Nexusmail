import 'dart:io';
import 'package:path_provider/path_provider.dart';
import '../models/account.dart';
import 'cloud_service.dart';

class SignatureSync {
  static String cloudName(NexusMailAccount a) {
    final p = a.signatureImage;
    if (p.isEmpty) return '';
    final ext = p.contains('.') ? p.split('.').last.toLowerCase() : 'png';
    return 'nexusmail-signatures/${a.id}.$ext';
  }

  static Future<void> uploadAll(CloudConfig c, List<NexusMailAccount> accounts) async {
    for (final a in accounts) {
      final name = cloudName(a);
      if (name.isEmpty) continue;
      final f = File(a.signatureImage);
      if (!await f.exists()) continue;
      await CloudService.putBytes(c, name, await f.readAsBytes());
    }
  }

  static Future<String?> download(CloudConfig c, String cloudPath, String accountId) async {
    if (cloudPath.isEmpty) return null;
    final bytes = await CloudService.getBytes(c, cloudPath);
    if (bytes == null) return null;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}signatures');
    if (!await dir.exists()) await dir.create(recursive: true);
    final ext = cloudPath.contains('.') ? cloudPath.split('.').last.toLowerCase() : 'png';
    final f = File('${dir.path}${Platform.pathSeparator}$accountId.$ext');
    await f.writeAsBytes(bytes, flush: true);
    return f.path;
  }
}
