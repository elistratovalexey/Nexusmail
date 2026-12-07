class Contact {
  final String id;
  final String name;
  final String email;
  final String phone;
  final String company;
  final String notes;
  final String source; // account | mail | manual
  final DateTime updatedAt;

  const Contact({
    required this.id,
    required this.name,
    required this.email,
    this.phone = '',
    this.company = '',
    this.notes = '',
    this.source = 'manual',
    required this.updatedAt,
  });

  String get display => name.trim().isNotEmpty ? name.trim() : email;
  String get initial => display.isNotEmpty ? display[0].toUpperCase() : '?';

  Contact copyWith({
    String? id,
    String? name,
    String? email,
    String? phone,
    String? company,
    String? notes,
    String? source,
    DateTime? updatedAt,
  }) =>
      Contact(
        id: id ?? this.id,
        name: name ?? this.name,
        email: email ?? this.email,
        phone: phone ?? this.phone,
        company: company ?? this.company,
        notes: notes ?? this.notes,
        source: source ?? this.source,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'phone': phone,
        'company': company,
        'notes': notes,
        'source': source,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory Contact.fromJson(Map<String, dynamic> j) => Contact(
        id: (j['id'] ?? '') as String,
        name: (j['name'] ?? '') as String,
        email: (j['email'] ?? '') as String,
        phone: (j['phone'] ?? '') as String,
        company: (j['company'] ?? '') as String,
        notes: (j['notes'] ?? '') as String,
        source: (j['source'] ?? 'manual') as String,
        updatedAt: DateTime.tryParse((j['updatedAt'] ?? '') as String) ?? DateTime.now(),
      );
}
