class MailRule {
  final String id;
  final bool enabled;
  final String field; // from | subject | any
  final String contains;
  final String action; // move | delete | seen | flag
  final String targetFolder;

  const MailRule({
    required this.id,
    this.enabled = true,
    this.field = 'any',
    required this.contains,
    this.action = 'seen',
    this.targetFolder = '',
  });

  MailRule copyWith({
    String? id,
    bool? enabled,
    String? field,
    String? contains,
    String? action,
    String? targetFolder,
  }) =>
      MailRule(
        id: id ?? this.id,
        enabled: enabled ?? this.enabled,
        field: field ?? this.field,
        contains: contains ?? this.contains,
        action: action ?? this.action,
        targetFolder: targetFolder ?? this.targetFolder,
      );

  String get title {
    final f = field == 'from' ? 'Отправитель' : (field == 'subject' ? 'Тема' : 'Везде');
    return '$f содержит «$contains»';
  }

  String get actionTitle {
    switch (action) {
      case 'move':
        return 'Переместить в «$targetFolder»';
      case 'delete':
        return 'Удалить в корзину';
      case 'flag':
        return 'Пометить звездой';
      default:
        return 'Отметить прочитанным';
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'enabled': enabled,
        'field': field,
        'contains': contains,
        'action': action,
        'targetFolder': targetFolder,
      };

  factory MailRule.fromJson(Map<String, dynamic> j) => MailRule(
        id: (j['id'] ?? '') as String,
        enabled: (j['enabled'] ?? true) as bool,
        field: (j['field'] ?? 'any') as String,
        contains: (j['contains'] ?? '') as String,
        action: (j['action'] ?? 'seen') as String,
        targetFolder: (j['targetFolder'] ?? '') as String,
      );
}
