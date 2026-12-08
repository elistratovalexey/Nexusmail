import 'package:enough_mail/enough_mail.dart';
import '../models/account.dart';
import 'mail_service.dart';
import 'message_store.dart';

const accountHeader = 'x-nexusmail-account';

String? accountOf(MimeMessage m) =>
    m.getHeaderValue(accountHeader) ?? m.getHeaderValue('X-NexusMail-Account');

void tagAccount(MimeMessage m, String id) {
  if ((m.getHeaderValue(accountHeader) ?? '').isEmpty) m.addHeader(accountHeader, id);
}

class MailHub {
  final Map<String, MailService> _by = {};
  MailService? fallback;

  MailService? byId(String? id) => id == null ? null : _by[id];
  List<MailService> get services => _by.values.where((s) => s.isConnected).toList();
  bool get anyConnected => services.isNotEmpty;

  Future<void> sync(List<NexusMailAccount> accounts,
      {MailService? primary, String? currentId,
      void Function(String label, int done, int total)? onProgress}) async {
    if (primary != null) fallback = primary;
    for (final id in _by.keys.toList()) {
      if (!accounts.any((a) => a.id == id)) {
        final s = _by.remove(id);
        if (s != null && s != primary) await s.disconnect();
      }
    }
    // по одному подключению на email
    final uniq = <String, NexusMailAccount>{};
    for (final a in accounts) {
      uniq.putIfAbsent(a.email.trim().toLowerCase(), () => a);
    }
    final all = uniq.values.toList();
    var idx = 0;
    for (final a in all) {
      idx++;
      onProgress?.call('Подключение: ${a.email}', idx - 1, all.isEmpty ? 1 : all.length);
      if (a.needsPassword) continue;
      if (a.id == currentId && primary != null && primary.isConnected) {
        fallback = primary;
        _by[a.id] = primary;
        continue;
      }
      final existing = _by[a.id];
      if (existing != null && existing.isConnected) continue;
      final s = MailService();
      try {
        await s.connect(a);
        _by[a.id] = s;
      } catch (_) {}
      onProgress?.call('Подключено: ${a.email}', idx, all.isEmpty ? 1 : all.length);
    }
  }

  MailService _route(MimeMessage m) {
    final s = byId(accountOf(m));
    if (s != null && s.isConnected) return s;
    final f = fallback;
    if (f != null && f.isConnected) return f;
    final live = services;
    if (live.isNotEmpty) return live.first;
    if (s != null) return s;
    if (f != null) return f;
    throw Exception('Нет подключённых аккаунтов');
  }

  Map<MailService, List<MimeMessage>> _group(List<MimeMessage> msgs) {
    final out = <MailService, List<MimeMessage>>{};
    for (final m in msgs) {
      out.putIfAbsent(_route(m), () => <MimeMessage>[]).add(m);
    }
    return out;
  }

  Future<void> setSeenBulk(List<MimeMessage> msgs, bool seen, {String? folderPath}) async {
    for (final e in _group(msgs).entries) {
      await e.key.setSeenBulk(e.value, seen, folderPath: folderPath);
    }
  }

  Future<void> setFlaggedBulk(List<MimeMessage> msgs, bool flagged, {String? folderPath}) async {
    for (final e in _group(msgs).entries) {
      await e.key.setFlaggedBulk(e.value, flagged, folderPath: folderPath);
    }
  }

  Future<void> removeBulk(List<MimeMessage> msgs, {String? folderPath}) async {
    for (final e in _group(msgs).entries) {
      await e.key.removeBulk(e.value, folderPath: folderPath);
    }
  }

  Future<void> moveBulk(List<MimeMessage> msgs, Mailbox target, {String? folderPath}) async {
    for (final e in _group(msgs).entries) {
      await e.key.moveBulk(e.value, target, folderPath: folderPath);
    }
  }

  Future<void> purgeBulk(List<MimeMessage> msgs, {String? folderPath}) async {
    for (final e in _group(msgs).entries) {
      await e.key.purgeBulk(e.value, folderPath: folderPath);
    }
  }

  Future<StoredMessage> openMessage(MimeMessage m,
      {String? folderPath, bool forceRefresh = false}) async {
    return _route(m).openMessage(m, folderPath: folderPath, forceRefresh: forceRefresh);
  }

  Future<String> ensureAttachmentFile(MimeMessage m, StoredAttachment a,
      {String? folderPath}) async {
    return _route(m).ensureAttachmentFile(m, a, folderPath: folderPath);
  }

  Future<void> disconnectAll() async {
    for (final s in _by.values) {
      try {
        await s.disconnect();
      } catch (_) {}
    }
    _by.clear();
  }
}
