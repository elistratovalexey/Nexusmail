class CachedMail {
  final int? uid;
  final String subject;
  final String fromName;
  final String fromEmail;
  final String date;
  final bool seen;

  const CachedMail({
    required this.uid,
    required this.subject,
    required this.fromName,
    required this.fromEmail,
    required this.date,
    required this.seen,
  });

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'subject': subject,
        'fromName': fromName,
        'fromEmail': fromEmail,
        'date': date,
        'seen': seen,
      };

  factory CachedMail.fromJson(Map<String, dynamic> j) => CachedMail(
        uid: j['uid'] as int?,
        subject: (j['subject'] ?? '') as String,
        fromName: (j['fromName'] ?? '') as String,
        fromEmail: (j['fromEmail'] ?? '') as String,
        date: (j['date'] ?? '') as String,
        seen: (j['seen'] ?? false) as bool,
      );
}
