import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:live_activity_kit/live_activity_kit.dart';

/// Shows the rest countdown in Android's ongoing notification while the app is
/// backgrounded. iOS support needs its Live Activity extension configured.
abstract final class RestTimerDisplay {
  static const _activityId = 'get-fit-rest-timer';

  static Future<void> showUntil(DateTime endsAt) async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final content = LA.column([
        LA.text('Get Fit • Rest timer', size: 14),
        LA.countdown(endsAt, size: 24, weight: FontWeight.bold),
      ], spacing: 4);
      if (await LiveActivity.isRunning(_activityId)) {
        await LiveActivity.update(
          id: _activityId,
          lockScreen: content,
          merge: false,
        );
      } else {
        await LiveActivity.show(id: _activityId, lockScreen: content);
      }
    } catch (_) {
      // The in-app timer continues if notifications are unavailable.
    }
  }

  static Future<void> end() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await LiveActivity.endAll(immediate: true);
    } catch (_) {
      // A notification may not have been created on this device.
    }
  }
}
