import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'feed_model.dart';

class WeeklyVolume {
  const WeeklyVolume({required this.volume, required this.workoutCount});

  final double volume;
  final int workoutCount;
}

class ProgressModel {
  static const weeksToShow = 5;
  static const _shareBatchSize = 10;

  Future<void> shareWithFriends({
    required String senderUid,
    required String senderName,
    required Iterable<String> recipientUids,
    required String summary,
    required String message,
    required Uint8List graphImage,
  }) async {
    final recipients = recipientUids.toSet()..remove(senderUid);
    if (recipients.isEmpty) {
      throw ArgumentError.value(recipientUids, 'recipientUids');
    }

    final recipientList = recipients.toList();
    final db = FirebaseFirestore.instance;
    for (
      var start = 0;
      start < recipientList.length;
      start += _shareBatchSize
    ) {
      final batch = db.batch();
      for (final recipientUid
          in recipientList.skip(start).take(_shareBatchSize)) {
        final item = FeedRules.feedFor(recipientUid).doc();
        batch.set(
          item,
          FeedRules.progressShareEntry(
            senderUid: senderUid,
            senderName: senderName,
            summary: summary,
            message: message,
            graphImage: graphImage,
          ),
        );
      }
      await batch.commit();
    }
  }

  Stream<List<WeeklyVolume>> watchWeeklyVolume({DateTime? today}) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      return Stream<List<WeeklyVolume>>.error(
        StateError('Please sign in first.'),
      );
    }

    final thisWeek = _weekStart(today ?? DateTime.now());
    final firstWeek = thisWeek.subtract(
      const Duration(days: 7 * (weeksToShow - 1)),
    );
    final logs = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('workoutLogs')
        .where(
          'completedAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(firstWeek),
          isLessThan: Timestamp.fromDate(thisWeek.add(const Duration(days: 7))),
        )
        .orderBy('completedAt');

    return logs.snapshots().asyncMap((snapshot) async {
      final volumes = List<double>.filled(weeksToShow, 0);
      final workoutCounts = List<int>.filled(weeksToShow, 0);
      for (final workout in snapshot.docs) {
        final completedAt = workout.data()['completedAt'];
        if (completedAt is! Timestamp) continue;

        final completedWeek = _weekStart(completedAt.toDate());
        final elapsedWeeks =
            (_calendarDayNumber(completedWeek) -
                _calendarDayNumber(firstWeek)) ~/
            7;
        final weekIndex = elapsedWeeks;
        if (weekIndex < 0 || weekIndex >= weeksToShow) continue;
        workoutCounts[weekIndex]++;
        volumes[weekIndex] += await _workoutVolume(workout);
      }
      return [
        for (var index = 0; index < weeksToShow; index++)
          WeeklyVolume(
            volume: volumes[index],
            workoutCount: workoutCounts[index],
          ),
      ];
    });
  }

  DateTime _weekStart(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  int _calendarDayNumber(DateTime date) => DateTime.utc(
    date.year,
    date.month,
    date.day,
  ).difference(DateTime.utc(1970)).inDays;

  Future<double> _workoutVolume(
    QueryDocumentSnapshot<Map<String, dynamic>> workout,
  ) async {
    final data = workout.data();
    final List entries;
    final exercises = data['exercises'];
    if (exercises is List && exercises.isNotEmpty) {
      entries = exercises;
    } else {
      final sets = await workout.reference.collection('sets').get();
      entries = sets.docs.map((set) => set.data()).toList();
    }

    var volume = 0.0;
    for (final entry in entries) {
      if (entry is! Map) continue;
      final weight = entry['weight'];
      final reps = entry['reps'];
      final sets = entry['sets'];
      if (weight is! num || reps is! num) continue;
      if (sets is num && (!sets.isFinite || sets != sets.toInt())) continue;
      final setCount = sets is num ? sets.toInt() : 1;
      if (!weight.isFinite ||
          !reps.isFinite ||
          weight < 0 ||
          weight > 10000 ||
          reps < 1 ||
          reps > 1000 ||
          reps != reps.toInt() ||
          setCount < 1 ||
          setCount > 100) {
        continue;
      }
      volume += weight.toDouble() * reps * setCount;
    }
    return volume;
  }
}
