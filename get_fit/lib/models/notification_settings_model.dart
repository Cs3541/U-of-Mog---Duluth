import 'package:cloud_firestore/cloud_firestore.dart';

class NotificationSettings {
  final bool broadcasts;
  final bool friends;
  final bool activity;

  const NotificationSettings({
    this.broadcasts = true,
    this.friends = true,
    this.activity = true,
  });

  factory NotificationSettings.fromMap(Map<String, dynamic>? d) {
    return NotificationSettings(
      broadcasts: d?[NotificationSettingsRules.broadcastsKey] != false,
      friends: d?[NotificationSettingsRules.friendsKey] != false,
      activity: d?[NotificationSettingsRules.activityKey] != false,
    );
  }
}

class NotificationSettingsRules {
  static const String broadcastsKey = 'notifyBroadcasts';
  static const String friendsKey = 'notifyFriends';
  static const String activityKey = 'notifyActivity';

  static DocumentReference<Map<String, dynamic>> userDoc(String uid) =>
      FirebaseFirestore.instance.collection('users').doc(uid);

  static Stream<NotificationSettings> watch(String uid) {
    return userDoc(uid)
        .snapshots()
        .map((doc) => NotificationSettings.fromMap(doc.data()));
  }

  static Future<String?> set(String uid, String key, bool value) async {
    try {
      await userDoc(uid).set({key: value}, SetOptions(merge: true));
      return null;
    } catch (_) {
      return 'Could not save your setting. Try again.';
    }
  }
}