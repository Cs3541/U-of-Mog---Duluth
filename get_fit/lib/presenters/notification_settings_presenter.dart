import 'package:firebase_auth/firebase_auth.dart';
import '../models/notification_settings_model.dart';

class NotificationSettingsPresenter {
  String? get currentUid => FirebaseAuth.instance.currentUser?.uid;

  Stream<NotificationSettings> watchSettings() {
    final uid = currentUid;
    if (uid == null) return Stream.value(const NotificationSettings());
    return NotificationSettingsRules.watch(uid);
  }

  Future<String?> setBroadcasts(bool on) =>
      _set(NotificationSettingsRules.broadcastsKey, on);

  Future<String?> setFriends(bool on) =>
      _set(NotificationSettingsRules.friendsKey, on);

  Future<String?> setActivity(bool on) =>
      _set(NotificationSettingsRules.activityKey, on);

  Future<String?> _set(String key, bool on) {
    final uid = currentUid;
    if (uid == null) return Future.value('You are not signed in.');
    return NotificationSettingsRules.set(uid, key, on);
  }
}