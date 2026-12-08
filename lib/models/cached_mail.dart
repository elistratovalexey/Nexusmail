class CachedMail {
  final int? uid;
  final String account;
  final String subject;
  final String fromName;
  final String fromEmail;
  final String date;
  final bool seen;

  const CachedMail({
    required this.uid,
    this.account = '',
    required this.subject,
    required this.fromName,
    required this.fromEmail,
    required this.date,
    required this.seen,
  });

  Map<String, dynamic> toJson() => {
        'uid': uid,
        'account': account,
        'subject': subject,
        'fromName': fromName,
        'fromEmail': fromEmail,
        'date': date,
        'seen': seen,
      };

  factory CachedMail.fromJson(Map<String, dynamic> j) => CachedMail(
        uid: j['uid'] as int?,
        account: (j['account'] ?? '') as String,
        subject: (j['subject'] ?? '') as String,
        fromName: (j['fromName'] ?? '') as String,
        fromEmail: (j['fromEmail'] ?? '') as String,
        date: (j['date'] ?? '') as String,
        seen: (j['seen'] ?? false) as bool,
      );
}
