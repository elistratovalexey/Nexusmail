import 'dart:convert';
import '../models/account.dart';
import '../models/contact.dart';
import '../models/mail_rule.dart';

class BackupData {
  final List<NexusMailAccount> accounts;
  final List<Contact> contacts;
  final List<MailRule> rules;
  final Map<String, dynamic> settings;
  const BackupData({
    required this.accounts,
    required this.contacts,
    required this.rules,
    required this.settings,
  });
}

class BackupService {
  static const cloudFile = 'nexusmail-backup.json';

  static String encode({
    required List<NexusMailAccount> accounts,
    required List<Contact> contacts,
    required List<MailRule> rules,
    required Map<String, dynamic> settings,
  }) {
    final s = Map<String, dynamic>.from(settings)..remove('cloudPassword');
    return jsonEncode({
      'app': 'NexusMail',
      'type': 'backup',
      'schema': 1,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'note': 'Пароли почты и пароль облака не включены в копию.',
      'accounts': accounts.map((e) => e.toCloudJson()).toList(),
      'contacts': contacts.map((e) => e.toJson()).toList(),
      'rules': rules.map((e) => e.toJson()).toList(),
      'settings': s,
    });
  }

  static BackupData decode(String body) {
    final j = jsonDecode(body) as Map;
    List<Map<String, dynamic>> arr(String k) {
      final l = (j[k] as List?) ?? const [];
      return l.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    }

    return BackupData(
      accounts: arr('accounts').map(NexusMailAccount.fromCloudJson).toList(),
      contacts: arr('contacts').map(Contact.fromJson).toList(),
      rules: arr('rules').map(MailRule.fromJson).toList(),
      settings: j['settings'] is Map ? Map<String, dynamic>.from(j['settings'] as Map) : <String, dynamic>{},
    );
  }
}
