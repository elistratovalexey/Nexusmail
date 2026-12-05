import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/account.dart';
import '../../providers/mail_providers.dart';

class AddAccountScreen extends ConsumerStatefulWidget {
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
  };

  void _applyPreset(String p) {
    final v = _presets[p];
    if (v != null) setState(() {
      _imapHostCtrl.text = v['imap'] as String;
      _imapPortCtrl.text = v['imapPort'].toString();
      _smtpHostCtrl.text = v['smtp'] as String;
      _smtpPortCtrl.text = v['smtpPort'].toString();
    });
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    final account = NexusMailAccount(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: _nameCtrl.text,
      email: _emailCtrl.text,
      imapHost: _imapHostCtrl.text,
      imapPort: int.parse(_imapPortCtrl.text),
      smtpHost: _smtpHostCtrl.text,
      smtpPort: int.parse(_smtpPortCtrl.text),
      username: _userCtrl.text,
      password: _passCtrl.text,
      useSSL: _useSSL,
    );

    try {
      final service = ref.read(mailServiceProvider);
      await service.connect(account);
      ref.read(accountsProvider.notifier).addAccount(account);
      ref.read(currentAccountProvider.notifier).state = account;
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Ошибка: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Добавить аккаунт'), centerTitle: true),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Быстрый выбор:', style: Theme.of(context).textTheme.titleMedium),
              SizedBox(height: 8),
              Wrap(spacing: 8, children: _presets.keys.map((p) => ActionChip(label: Text(p), onPressed: () => _applyPreset(p))).toList()),
              SizedBox(height: 24),
              TextFormField(controller: _nameCtrl, decoration: InputDecoration(labelText: 'Ваше имя', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (v) => v!.isEmpty ? 'Введите имя' : null),
              SizedBox(height: 16),
              TextFormField(controller: _emailCtrl, decoration: InputDecoration(labelText: 'Email', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), keyboardType: TextInputType.emailAddress, validator: (v) => !v!.contains('@') ? 'Некорректный email' : null),
              SizedBox(height: 24),
              Text('IMAP (входящие):', style: Theme.of(context).textTheme.titleMedium),
              SizedBox(height: 8),
              TextFormField(controller: _imapHostCtrl, decoration: InputDecoration(labelText: 'IMAP сервер', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (v) => v!.isEmpty ? 'Введите сервер' : null),
              SizedBox(height: 8),
              TextFormField(controller: _imapPortCtrl, decoration: InputDecoration(labelText: 'IMAP порт', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), keyboardType: TextInputType.number, validator: (v) => v!.isEmpty ? 'Введите порт' : null),
              SizedBox(height: 24),
              Text('SMTP (исходящие):', style: Theme.of(context).textTheme.titleMedium),
              SizedBox(height: 8),
              TextFormField(controller: _smtpHostCtrl, decoration: InputDecoration(labelText: 'SMTP сервер', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (v) => v!.isEmpty ? 'Введите сервер' : null),
              SizedBox(height: 8),
              TextFormField(controller: _smtpPortCtrl, decoration: InputDecoration(labelText: 'SMTP порт', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), keyboardType: TextInputType.number, validator: (v) => v!.isEmpty ? 'Введите порт' : null),
              SizedBox(height: 24),
              TextFormField(controller: _userCtrl, decoration: InputDecoration(labelText: 'Логин', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), validator: (v) => v!.isEmpty ? 'Введите логин' : null),
              SizedBox(height: 16),
              TextFormField(controller: _passCtrl, decoration: InputDecoration(labelText: 'Пароль', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))), obscureText: true, validator: (v) => v!.isEmpty ? 'Введите пароль' : null),
              SizedBox(height: 16),
              SwitchListTile(title: Text('Использовать SSL/TLS'), value: _useSSL, onChanged: (v) => setState(() => _useSSL = v)),
              SizedBox(height: 24),
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _save,
                icon: _isLoading ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.save),
                label: Text(_isLoading ? 'Подключение...' : 'Сохранить и подключиться'),
                style: ElevatedButton.styleFrom(padding: EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); _emailCtrl.dispose(); _imapHostCtrl.dispose();
    _imapPortCtrl.dispose(); _smtpHostCtrl.dispose(); _smtpPortCtrl.dispose();
    _userCtrl.dispose(); _passCtrl.dispose();
    super.dispose();
  }
}
