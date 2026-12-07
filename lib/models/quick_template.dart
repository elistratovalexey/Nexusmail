class QuickTemplate {
  final String id;
  final String title;
  final String text;

  const QuickTemplate({required this.id, required this.title, required this.text});

  QuickTemplate copyWith({String? title, String? text}) =>
      QuickTemplate(id: id, title: title ?? this.title, text: text ?? this.text);

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'text': text};

  factory QuickTemplate.fromJson(Map<String, dynamic> j) => QuickTemplate(
        id: (j['id'] ?? '') as String,
        title: (j['title'] ?? '') as String,
        text: (j['text'] ?? '') as String,
      );
}
