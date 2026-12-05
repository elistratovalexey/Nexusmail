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
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _imapHostController = TextEditingController();
  final _imapPortController = TextEditingController(text: '993');
  final _smtpHostController = TextEditingController();
  final _smtpPortController = TextEditingController(text: '465');
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _useSSL = true;
  bool _isLoading = false;

  // Пресеты для популярных почтовых сервисов
  final Map<String, Map<String, dynamic>> _presets = {
    'Gmail': {
      'imap': 'imap.gmail.com',
      'imapPort': 993,
      'smtp': 'smtp.gmail.com',
      'smtpPort': 465,
    },
    'Yandex': {
      'imap': 'imap.yandex.ru',
      'imapPort': 993,
      'smtp': 'smtp.yandex.ru',
      'smtpPort': 465,
    },
    'Mail.ru': {
      'imap': 'imap.mail.ru',
      'imapPort': 993,
      'smtp': 'smtp.mail.ru',
      'smtpPort': 465,
    },
  };

  void _applyPreset(String provider) {
    final preset = _presets[provider];
    if (preset != null) {
      setState(() {
        _imapHostController.text = preset['imap'] as String;
        _imapPortController.text = preset['imapPort'].toString();
        _smtpHostController.text = preset['smtp'] as String;
        _smtpPortController.text = preset['smtpPort'].toString();
      });
    }
  }

  Future<void> _saveAccount() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final account = MailAccount(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      name: _nameController.text,
      email: _emailController.text,
      imapHost: _imapHostController.text,
      imapPort: int.parse(_imapPortController.text),
      smtpHost: _smtpHostController.text,
      smtpPort: int.parse(_smtpPortController.text),
      username: _usernameController.text,
      password: _passwordController.text,
      useSSL: _useSSL,
    );

    try {
      final mailService = ref.read(mailServiceProvider);
      await mailService.connectImap(account);
      
      ref.read(accountsProvider.notifier).addAccount(account);
      ref.read(currentAccountProvider.notifier).state = account;
      
      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ошибка подключения: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Добавить аккаунт'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Выбор пресета
              Text('Быстрый выбор:', style: Theme.of(context).textTheme.titleMedium),
              SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: _presets.keys.map((provider) {
                  return ActionChip(
                    label: Text(provider),
                    onPressed: () => _applyPreset(provider),
                  );
                }).toList(),
              ),
              SizedBox(height: 24),

              // Основные поля
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: 'Ваше имя',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) => v!.isEmpty ? 'Введите имя' : null,
              ),
              SizedBox(height: 16),

              TextFormField(
                controller: _emailController,
                decoration: InputDecoration(
                  labelText: 'Email',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                keyboardType: TextInputType.emailAddress,
                validator: (v) => !v!.contains('@') ? 'Некорректный email' : null,
              ),
              SizedBox(height: 24),

              // IMAP настройки
              Text('IMAP (входящие):', style: Theme.of(context).textTheme.titleMedium),
              SizedBox(height: 8),
              TextFormField(
                controller: _imapHostController,
                decoration: InputDecoration(
                  labelText: 'IMAP сервер',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) => v!.isEmpty ? 'Введите IMAP сервер' : null,
              ),
              SizedBox(height: 8),
              TextFormField(
                controller: _imapPortController,
                decoration: InputDecoration(
                  labelText: 'IMAP порт',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                keyboardType: TextInputType.number,
                validator: (v) => v!.isEmpty ? 'Введите порт' : null,
              ),
              SizedBox(height: 24),

              // SMTP настройки
              Text('SMTP (исходящие):', style: Theme.of(context).textTheme.titleMedium),
              SizedBox(height: 8),
              TextFormField(
                controller: _smtpHostController,
                decoration: InputDecoration(
                  labelText: 'SMTP сервер',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) => v!.isEmpty ? 'Введите SMTP сервер' : null,
              ),
              SizedBox(height: 8),
              TextFormField(
                controller: _smtpPortController,
                decoration: InputDecoration(
                  labelText: 'SMTP порт',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                keyboardType: TextInputType.number,
                validator: (v) => v!.isEmpty ? 'Введите порт' : null,
              ),
              SizedBox(height: 24),

              // Учётные данные
              TextFormField(
                controller: _usernameController,
                decoration: InputDecoration(
                  labelText: 'Логин (обычно email)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) => v!.isEmpty ? 'Введите логин' : null,
              ),
              SizedBox(height: 16),

              TextFormField(
                controller: _passwordController,
                decoration: InputDecoration(
                  labelText: 'Пароль',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                obscureText: true,
                validator: (v) => v!.isEmpty ? 'Введите пароль' : null,
              ),
              SizedBox(height: 16),

              SwitchListTile(
                title: Text('Использовать SSL/TLS'),
                value: _useSSL,
                onChanged: (v) => setState(() => _useSSL = v),
              ),
              SizedBox(height: 24),

              // Кнопка сохранения
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _saveAccount,
                icon: _isLoading ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.save),
                label: Text(_isLoading ? 'Подключение...' : 'Сохранить и подключиться'),
                style: ElevatedButton.styleFrom(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _imapHostController.dispose();
    _imapPortController.dispose();
    _smtpHostController.dispose();
    _smtpPortController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }
}
