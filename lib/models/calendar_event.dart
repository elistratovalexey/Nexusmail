import 'package:flutter/material.dart';

const calendarPalette = <Color>[
  Color(0xFF4C6EF5), Color(0xFFD6336C), Color(0xFFF59F00), Color(0xFF0CA678),
  Color(0xFF7048E8), Color(0xFF1098AD), Color(0xFFE03131), Color(0xFF66A80F),
];

class CalBook {
  final String id;
  final String name;
  final int color;
  final bool visible;
  final String source;

  const CalBook({
    required this.id,
    required this.name,
    required this.color,
    this.visible = true,
    this.source = 'local',
  });

  Color get tint => Color(color);

  CalBook copyWith({String? name, int? color, bool? visible}) => CalBook(
        id: id,
        name: name ?? this.name,
        color: color ?? this.color,
        visible: visible ?? this.visible,
        source: source,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'color': color, 'visible': visible, 'source': source};

  factory CalBook.fromJson(Map<String, dynamic> j) => CalBook(
        id: (j['id'] ?? '') as String,
        name: (j['name'] ?? 'Календарь') as String,
        color: (j['color'] ?? 0xFF4C6EF5) as int,
        visible: (j['visible'] ?? true) as bool,
        source: (j['source'] ?? 'local') as String,
      );
}

enum CalRepeat { none, daily, weekly, monthly, yearly }

class CalEvent {
  final String id;
  final String bookId;
  final String title;
  final DateTime start;
  final DateTime end;
  final bool allDay;
  final String location;
  final String description;
  final String organizer;
  final List<String> attendees;
  final String status;
  final int reminderMinutes;
  final CalRepeat repeat;
  final DateTime? repeatUntil;
  final DateTime updatedAt;

  const CalEvent({
    required this.id,
    required this.bookId,
    required this.title,
    required this.start,
    required this.end,
    this.allDay = false,
    this.location = '',
    this.description = '',
    this.organizer = '',
    this.attendees = const [],
    this.status = 'confirmed',
    this.reminderMinutes = -1,
    this.repeat = CalRepeat.none,
    this.repeatUntil,
    required this.updatedAt,
  });

  Duration get duration => end.difference(start);

  CalEvent copyWith({
    String? id,
    String? bookId,
    String? title,
    DateTime? start,
    DateTime? end,
    bool? allDay,
    String? location,
    String? description,
    String? organizer,
    List<String>? attendees,
    String? status,
    int? reminderMinutes,
    CalRepeat? repeat,
    DateTime? repeatUntil,
    bool clearRepeatUntil = false,
    DateTime? updatedAt,
  }) =>
      CalEvent(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        title: title ?? this.title,
        start: start ?? this.start,
        end: end ?? this.end,
        allDay: allDay ?? this.allDay,
        location: location ?? this.location,
        description: description ?? this.description,
        organizer: organizer ?? this.organizer,
        attendees: attendees ?? this.attendees,
        status: status ?? this.status,
        reminderMinutes: reminderMinutes ?? this.reminderMinutes,
        repeat: repeat ?? this.repeat,
        repeatUntil: clearRepeatUntil ? null : (repeatUntil ?? this.repeatUntil),
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'bookId': bookId,
        'title': title,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'allDay': allDay,
        'location': location,
        'description': description,
        'organizer': organizer,
        'attendees': attendees,
        'status': status,
        'reminderMinutes': reminderMinutes,
        'repeat': repeat.name,
        'repeatUntil': repeatUntil?.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory CalEvent.fromJson(Map<String, dynamic> j) => CalEvent(
        id: (j['id'] ?? '') as String,
        bookId: (j['bookId'] ?? 'personal') as String,
        title: (j['title'] ?? 'Без названия') as String,
        start: DateTime.tryParse((j['start'] ?? '') as String) ?? DateTime.now(),
        end: DateTime.tryParse((j['end'] ?? '') as String) ?? DateTime.now().add(const Duration(hours: 1)),
        allDay: (j['allDay'] ?? false) as bool,
        location: (j['location'] ?? '') as String,
        description: (j['description'] ?? '') as String,
        organizer: (j['organizer'] ?? '') as String,
        attendees: ((j['attendees'] as List?) ?? const []).map((e) => '$e').toList(),
        status: (j['status'] ?? 'confirmed') as String,
        reminderMinutes: (j['reminderMinutes'] ?? -1) as int,
        repeat: CalRepeat.values.firstWhere(
          (e) => e.name == (j['repeat'] ?? 'none'),
          orElse: () => CalRepeat.none,
        ),
        repeatUntil: DateTime.tryParse((j['repeatUntil'] ?? '') as String),
        updatedAt: DateTime.tryParse((j['updatedAt'] ?? '') as String) ?? DateTime.now(),
      );

  /// Разворачивает повторения в occurrences внутри диапазона.
  List<CalEvent> expand(DateTime from, DateTime to) {
    if (repeat == CalRepeat.none) {
      return (end.isAfter(from) && start.isBefore(to)) ? [this] : const [];
    }
    final out = <CalEvent>[];
    var s = start;
    final limit = repeatUntil == null ? to : (repeatUntil!.isBefore(to) ? repeatUntil! : to);
    var guard = 0;
    while (s.isBefore(limit) && guard < 600) {
      final e = s.add(duration);
      if (e.isAfter(from) && s.isBefore(to)) {
        out.add(copyWith(id: '$id@${s.millisecondsSinceEpoch}', start: s, end: e));
      }
      switch (repeat) {
        case CalRepeat.daily:
          s = s.add(const Duration(days: 1));
          break;
        case CalRepeat.weekly:
          s = s.add(const Duration(days: 7));
          break;
        case CalRepeat.monthly:
          s = DateTime(s.year, s.month + 1, s.day, s.hour, s.minute);
          break;
        case CalRepeat.yearly:
          s = DateTime(s.year + 1, s.month, s.day, s.hour, s.minute);
          break;
        case CalRepeat.none:
          return out;
      }
      guard++;
    }
    return out;
  }
}
