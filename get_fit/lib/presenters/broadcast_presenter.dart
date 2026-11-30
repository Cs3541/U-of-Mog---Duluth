import 'package:firebase_auth/firebase_auth.dart';
import '../models/broadcast_model.dart';

class BroadcastPresenter {
  String? get currentUid => FirebaseAuth.instance.currentUser?.uid;

  Stream<bool> watchIsAdmin() {
    final uid = currentUid;
    if (uid == null) return Stream.value(false);
    return BroadcastRules.watchIsAdmin(uid);
  }

  Stream<List<Broadcast>> watchRecent() => BroadcastRules.watchRecent();

  Stream<List<Broadcast>> watchHistory() => BroadcastRules.watchAll();

  Stream<DateTime?> watchLastSeen() {
    final uid = currentUid;
    if (uid == null) return Stream.value(null);
    return BroadcastRules.watchLastSeen(uid);
  }

  List<Broadcast> unseen(List<Broadcast> all, DateTime? lastSeen) {
    final uid = currentUid;
    if (uid == null) return [];
    return all
        .where((b) =>
            b.sentAt != null &&
            b.isFor(uid) &&
            (lastSeen == null || b.sentAt!.isAfter(lastSeen)))
        .toList();
  }

  String? validate(String title, String message) =>
      BroadcastRules.validate(title, message);

  Future<List<String>> findInactiveUids(int days) =>
      BroadcastRules.findInactiveUids(days);

  Future<String?> send(
    String title,
    String message, {
    int? inactiveDays,
    List<String> targetUids = const [],
  }) {
    final uid = currentUid;
    if (uid == null) return Future.value('You are not signed in.');
    return BroadcastRules.send(
      uid: uid,
      title: title,
      message: message,
      inactiveDays: inactiveDays,
      targetUids: targetUids,
    );
  }

  Future<String?> edit(String id, String title, String message) =>
      BroadcastRules.edit(id: id, title: title, message: message);

  Future<String?> remove(String id) => BroadcastRules.remove(id);

  Future<String?> dismiss(List<Broadcast> shown) {
    final uid = currentUid;
    if (uid == null || shown.isEmpty) return Future.value(null);
    final newest = shown
        .map((b) => b.sentAt!)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    return BroadcastRules.markSeen(uid, newest);
  }

  String audienceLabel(Broadcast b) {
    if (!b.isForInactive) return 'Sent to everyone';
    final count = b.targetUids.length;
    return 'Sent to $count inactive user${count == 1 ? '' : 's'} '
        '(${b.inactiveDays ?? '?'}+ days)';
  }
}