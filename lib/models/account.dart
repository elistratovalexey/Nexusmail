class MailAccount {
  final String id;
  final String name;
  final String email;
  final String imapHost;
  final int imapPort;
  final String smtpHost;
  final int smtpPort;
  final String username;
  final String password;
  final bool useSSL;

  MailAccount({
    required this.id,
    required this.name,
    required this.email,
    required this.imapHost,
    required this.imapPort,
    required this.smtpHost,
    required this.smtpPort,
    required this.username,
    required this.password,
    this.useSSL = true,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'imapHost': imapHost,
    'imapPort': imapPort,
    'smtpHost': smtpHost,
    'smtpPort': smtpPort,
    'username': username,
    'password': password,
    'useSSL': useSSL,
  };

  factory MailAccount.fromJson(Map<String, dynamic> json) => MailAccount(
    id: json['id'],
    name: json['name'],
    email: json['email'],
    imapHost: json['imapHost'],
    imapPort: json['imapPort'],
    smtpHost: json['smtpHost'],
    smtpPort: json['smtpPort'],
    username: json['username'],
    password: json['password'],
    useSSL: json['useSSL'] ?? true,
  );
}
