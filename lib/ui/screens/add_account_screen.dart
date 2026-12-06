import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/account.dart';
import '../../providers/mail_providers.dart';
import '../../services/cloud_sync.dart';

class AddAccountScreen extends ConsumerStatefulWidget {
  final NexusMailAccount? existing;
  const AddAccountScreen({super.key, this.existing});
  @override
  ConsumerState<AddAccountScreen> createState() => _AddAccountScreenState();
}

class _AddAccountScreenState extends ConsumerState<AddAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _imapHostCtrl = TextEditingController();
  final _imapPortCtrl = TextEditingController(text: '993');
  final _smtpHostCtrl = TextEditingController();
  final _smtpPortCtrl = TextEditingController(text: '465');
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _useSSL = true;
  bool _isLoading = false;

  final Map<String, Map<String, dynamic>> _presets = {
    'Gmail': {'imap': 'imap.gmail.com', 'imapPort': 993, 'smtp': 'smtp.gmail.com', 'smtpPort': 465},
    'Yandex': {'imap': 'imap.yandex.ru', 'imapPort': 993, 'smtp': 'smtp.yandex.ru', 'smtpPort': 465},
    'Mail.ru': {'imap': 'imap.mail.ru', 'imapPort': 993, 'smtp': 'smtp.mail.ru', 'smtpPort': 465},
    'Outlook': {'imap': 'outlook.office365.com', 'imapPort': 993, 'smtp': 'smtp.office365.com', 'smtpPort': 587},
  };

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameCtrl.text = e.name;
      _emailCtrl.text = e.email;
      _imapHostCtrl.text = e.imapHost;
      _imapPortCtrl.text = '${e.imapPort}';
      _smtpHostCtrl.text = e.smtpHost;
      _smtpPortCtrl.text = '${e.smtpPort}';
      _userCtrl.text = e.username;
      _passCtrl.text = e.password;
      _useSSL = e.useSSL;
    }
  }

  void _applyPreset(String p) {
    final v = _presets[p];
    if (v == null) return;
    setState(() {
      _imapHostCtrl.text = v['imap'] as String;
      _imapPortCtrl.text = '${v['imapPort']}';
      _smtpHostCtrl.text = v['smtp'] as String;
      _smtpPortCtrl.text = '${v['smtpPort']}';
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    final account = NexusMailAccount(
      id: widget.existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: _nameCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      imapHost: _imapHostCtrl.text.trim(),
      imapPort: int.tryParse(_imapPortCtrl.text.trim()) ?? 993,
      smtpHost: _smtpHostCtrl.text.trim(),
      smtpPort: int.tryParse(_smtpPortCtrl.text.trim()) ?? 465,
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      useSSL: _useSSL,
    );
    try {
      final service = ref.read(mailServiceProvider);
      await service.connect(account);
      ref.read(accountsProvider.notifier).upsertAccount(account);
      ref.read(currentAccountProvider.notifier).state = account;
      ref.invalidate(foldersProvider);
      await autoSyncAccounts(ref);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  InputDecoration _dec(String label) =>
      InputDecoration(labelText: label, border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.existing == null ? 'Добавить аккаунт' : 'Изменить аккаунт')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Быстрый выбор:', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: _presets.keys.map((p) => ActionChip(label: Text(p), onPressed: () => _applyPreset(p))).toList(),
            ),
            const SizedBox(height: 20),
            TextFormField(controller: _nameCtrl, decoration: _dec('Ваше имя'), validator: (v) => (v ?? '').isEmpty ? 'Введите имя' : null),
            const SizedBox(height: 12),
            TextFormField(controller: _emailCtrl, decoration: _dec('Email'), keyboardType: TextInputType.emailAddress, validator: (v) => (v ?? '').contains('@') ? null : 'Некорректный email'),
            const SizedBox(height: 20),
            Text('IMAP (входящие)', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextFormField(controller: _imapHostCtrl, decoration: _dec('IMAP сервер'), validator: (v) => (v ?? '').isEmpty ? 'Введите сервер' : null),
            const SizedBox(height: 8),
            TextFormField(controller: _imapPortCtrl, decoration: _dec('IMAP порт'), keyboardType: TextInputType.number),
            const SizedBox(height: 20),
            Text('SMTP (исходящие)', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TextFormField(controller: _smtpHostCtrl, decoration: _dec('SMTP сервер'), validator: (v) => (v ?? '').isEmpty ? 'Введите сервер' : null),
            const SizedBox(height: 8),
            TextFormField(controller: _smtpPortCtrl, decoration: _dec('SMTP порт'), keyboardType: TextInputType.number),
            const SizedBox(height: 20),
            TextFormField(controller: _userCtrl, decoration: _dec('Логин'), validator: (v) => (v ?? '').isEmpty ? 'Введите логин' : null),
            const SizedBox(height: 12),
            TextFormField(
              controller: _passCtrl,
              decoration: _dec('Пароль приложения').copyWith(helperText: 'Пароль хранится только на устройстве и не выгружается в облако'),
              obscureText: true,
              validator: (v) => (v ?? '').isEmpty ? 'Введите пароль' : null,
            ),
            const SizedBox(height: 8),
            SwitchListTile(value: _useSSL, onChanged: (v) => setState(() => _useSSL = v), title: const Text('SSL/TLS')),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _isLoading ? null : _save,
              icon: _isLoading
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.save),
              label: Text(_isLoading ? 'Подключение...' : 'Сохранить и подключиться'),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _imapHostCtrl.dispose();
    _imapPortCtrl.dispose();
    _smtpHostCtrl.dispose();
    _smtpPortCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }
}
