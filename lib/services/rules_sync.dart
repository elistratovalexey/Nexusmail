import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/mail_rule.dart';
import '../providers/rules_providers.dart';
import '../providers/settings_providers.dart';
import 'cloud_service.dart';

const rulesCloudFile = 'nexusmail-rules.json';

String encodeRules(List<MailRule> list) => jsonEncode({
      'app': 'NexusMail',
      'type': 'rules',
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'rules': list.map((e) => e.toJson()).toList(),
    });

List<MailRule> decodeRules(String body) {
  final j = jsonDecode(body);
  final l = (j is Map ? j['rules'] : j) as List? ?? const [];
  return l.map((e) => MailRule.fromJson(Map<String, dynamic>.from(e as Map))).toList();
}

CloudConfig cloudFromSettings(WidgetRef ref) {
  final s = ref.read(settingsProvider);
  return CloudConfig(url: s.cloudUrl, user: s.cloudUser, password: s.cloudPassword);
}

Future<void> autoSyncRules(WidgetRef ref) async {
  final s = ref.read(settingsProvider);
  if (!s.cloudAuto || s.cloudUrl.trim().isEmpty) return;
  try {
    await CloudService.putJson(cloudFromSettings(ref), rulesCloudFile, encodeRules(ref.read(rulesProvider)));
  } catch (_) {}
}

Future<int> downloadRules(WidgetRef ref) async {
  final body = await CloudService.getJson(cloudFromSettings(ref), rulesCloudFile);
  if (body == null) return 0;
  final list = decodeRules(body);
  for (final r in list) {
    await ref.read(rulesProvider.notifier).upsert(r);
  }
  return list.length;
}
