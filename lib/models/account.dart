class NexusMailAccount {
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
  final String signature;
  final String signatureImage;
  final int updatedAtMs;

  const NexusMailAccount({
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
    this.signature = '',
    this.signatureImage = '',
    this.updatedAtMs = 0,
  });

  DateTime get updatedAt => DateTime.fromMillisecondsSinceEpoch(updatedAtMs);

  bool get needsPassword => password.isEmpty;

  NexusMailAccount copyWith({
    String? id,
    String? name,
    String? email,
    String? imapHost,
    int? imapPort,
    String? smtpHost,
    int? smtpPort,
    String? username,
    String? password,
    bool? useSSL,
    String? signature,
    String? signatureImage,
    DateTime? updatedAt,
  }) =>
      NexusMailAccount(
        id: id ?? this.id,
        name: name ?? this.name,
        email: email ?? this.email,
        imapHost: imapHost ?? this.imapHost,
        imapPort: imapPort ?? this.imapPort,
        smtpHost: smtpHost ?? this.smtpHost,
        smtpPort: smtpPort ?? this.smtpPort,
        username: username ?? this.username,
        password: password ?? this.password,
        useSSL: useSSL ?? this.useSSL,
        signature: signature ?? this.signature,
        signatureImage: signatureImage ?? this.signatureImage,
        updatedAtMs: updatedAt?.millisecondsSinceEpoch ?? this.updatedAtMs,
      );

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
        'signature': signature,
        'signatureImage': signatureImage,
        'updatedAt': updatedAt.toIso8601String(),
      };

  Map<String, dynamic> toCloudJson() {
    final m = toJson();
    m.remove('password');
    m.remove('signatureImage');
    return m;
  }

  factory NexusMailAccount.fromJson(Map<String, dynamic> j) => NexusMailAccount(
        id: (j['id'] ?? '') as String,
        name: (j['name'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        imapHost: (j['imapHost'] ?? '') as String,
        imapPort: (j['imapPort'] ?? 993) as int,
        smtpHost: (j['smtpHost'] ?? '') as String,
        smtpPort: (j['smtpPort'] ?? 465) as int,
        username: (j['username'] ?? '') as String,
        password: (j['password'] ?? '') as String,
        useSSL: (j['useSSL'] ?? true) as bool,
        signature: (j['signature'] ?? '') as String,
        signatureImage: (j['signatureImage'] ?? '') as String,
        updatedAtMs: DateTime.tryParse((j['updatedAt'] ?? '') as String)?.millisecondsSinceEpoch ?? 0,
      );

  factory NexusMailAccount.fromCloudJson(Map<String, dynamic> j) =>
      NexusMailAccount.fromJson({...j, 'password': '', 'signatureImage': j['signatureImage'] ?? ''});
}
