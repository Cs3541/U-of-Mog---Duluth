import 'package:cloud_firestore/cloud_firestore.dart';

class Broadcast {
  final String id;
  final String title;
  final String message;
  final DateTime? sentAt;
  final String audience;
  final int? inactiveDays;
  final List<String> targetUids;

  const Broadcast({
    required this.id,
    required this.title,
    required this.message,
    this.sentAt,
    this.audience = BroadcastRules.audienceAll,
    this.inactiveDays,
    this.targetUids = const [],
  });

  bool get isForInactive => audience == BroadcastRules.audienceInactive;

  bool isFor(String uid) => !isForInactive || targetUids.contains(uid);

  factory Broadcast.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final ts = d['sentAt'];
    final targets = d['targetUids'];
    return Broadcast(
      id: doc.id,
      title: (d['title'] as String?) ?? '',
      message: (d['message'] as String?) ?? '',
      sentAt: ts is Timestamp ? ts.toDate() : null,
      audience: (d['audience'] as String?) ?? BroadcastRules.audienceAll,
      inactiveDays: (d['inactiveDays'] as num?)?.toInt(),
      targetUids: targets is List ? targets.whereType<String>().toList() : [],
    );
  }
}

class BroadcastRules {
  static const int maxTitleLength = 60;
  static const int maxMessageLength = 300;
  static const String audienceAll = 'all';
  static const String audienceInactive = 'inactive';
  static const List<int> inactiveDayChoices = [3, 7, 14, 30];

  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static CollectionReference<Map<String, dynamic>> get broadcasts =>
      _db.collection('broadcasts');

  static DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      _db.collection('users').doc(uid);

  static DocumentReference<Map<String, dynamic>> profileDoc(String uid) =>
      _db.collection('profiles').doc(uid);

  static Stream<bool> watchIsAdmin(String uid) => _db
      .collection('admins')
      .doc(uid)
      .snapshots()
      .map((doc) => doc.exists)
      .handleError((_) => false);

  static Future<void> markActive(String uid) {
    return profileDoc(uid).set(
      {'lastActiveAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
  }

  static Future<List<String>> findInactiveUids(int days) async {
    final cutoff = DateTime.now().subtract(Duration(days: days));
    final snapshot = await _db.collection('profiles').get();
    final uids = <String>[];
    for (final doc in snapshot.docs) {
      final ts = doc.data()['lastActiveAt'];
      if (ts is! Timestamp || ts.toDate().isBefore(cutoff)) {
        uids.add(doc.id);
      }
    }
    return uids;
  }

  static Stream<List<Broadcast>> watchRecent({int limit = 10}) {
    return broadcasts
        .orderBy('sentAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(Broadcast.fromDoc).toList());
  }

  static Stream<List<Broadcast>> watchAll() {
    return broadcasts
        .orderBy('sentAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(Broadcast.fromDoc).toList());
  }

  static String? validate(String title, String message) {
    final t = title.trim();
    final m = message.trim();
    if (t.isEmpty) return 'Please enter a title.';
    if (m.isEmpty) return 'Please enter a message.';
    if (t.length > maxTitleLength) {
      return 'Title must be $maxTitleLength characters or less.';
    }
    if (m.length > maxMessageLength) {
      return 'Message must be $maxMessageLength characters or less.';
    }
    return null;
  }

  static Future<String?> send({
    required String uid,
    required String title,
    required String message,
    int? inactiveDays,
    List<String> targetUids = const [],
  }) async {
    final invalid = validate(title, message);
    if (invalid != null) return invalid;
    try {
      await broadcasts.add({
        'title': title.trim(),
        'message': message.trim(),
        'sentBy': uid,
        'sentAt': FieldValue.serverTimestamp(),
        if (inactiveDays == null) 'audience': audienceAll,
        if (inactiveDays != null) ...{
          'audience': audienceInactive,
          'inactiveDays': inactiveDays,
          'targetUids': targetUids,
        },
      });
      return null;
    } catch (_) {
      return 'Could not send. Make sure you are an admin.';
    }
  }

  static Future<String?> edit({
    required String id,
    required String title,
    required String message,
  }) async {
    final invalid = validate(title, message);
    if (invalid != null) return invalid;
    try {
      await broadcasts
          .doc(id)
          .update({'title': title.trim(), 'message': message.trim()});
      return null;
    } catch (_) {
      return 'Could not save changes.';
    }
  }

  static Future<String?> remove(String id) async {
    try {
      await broadcasts.doc(id).delete();
      return null;
    } catch (_) {
      return 'Could not remove the broadcast.';
    }
  }

  static Stream<DateTime?> watchLastSeen(String uid) {
    return userDoc(uid).snapshots().map((doc) {
      final ts = doc.data()?['lastBroadcastSeenAt'];
      return ts is Timestamp ? ts.toDate() : null;
    });
  }

  static Future<String?> markSeen(String uid, DateTime newest) async {
    try {
      await userDoc(uid).set(
        {'lastBroadcastSeenAt': Timestamp.fromDate(newest)},
        SetOptions(merge: true),
      );
      return null;
    } catch (_) {
      return 'Could not dismiss. Try again.';
    }
  }
}