import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';

import '../models/friend_model.dart';
import '../models/progress_model.dart';
import '../repositories/friend_repository.dart';

class ProgressChartData {
  const ProgressChartData({
    required this.values,
    required this.weeklyVolumes,
    required this.weekLabels,
    required this.volumeLabels,
    required this.hasWorkouts,
  });

  final List<double> values;
  final List<double> weeklyVolumes;
  final List<String> weekLabels;
  final List<String> volumeLabels;
  final bool hasWorkouts;

  factory ProgressChartData.fromWeeklyVolumes(
    List<WeeklyVolume> weeks, {
    DateTime? today,
  }) {
    final volumes = weeks
        .map(
          (week) =>
              week.volume.isFinite && week.volume >= 0 ? week.volume : 0.0,
        )
        .toList();
    var maxVolume = 0.0;
    for (final volume in volumes) {
      if (volume > maxVolume) maxVolume = volume;
    }

    final thisWeek = _weekStart(today ?? DateTime.now());
    final firstWeek = _weekStart(
      _addCalendarDays(thisWeek, -7 * (weeks.length - 1)),
    );
    return ProgressChartData(
      values: [
        for (final volume in volumes) maxVolume == 0 ? 0 : volume / maxVolume,
      ],
      weeklyVolumes: volumes,
      weekLabels: [
        for (var index = 0; index < weeks.length; index++)
          _formatDate(_addCalendarDays(firstWeek, 7 * index)),
      ],
      volumeLabels: [
        for (var index = 0; index < 5; index++)
          _formatVolume(maxVolume * index / 4),
      ],
      hasWorkouts: weeks.any(
        (week) =>
            week.workoutCount > 0 && week.volume.isFinite && week.volume > 0,
      ),
    );
  }

  ProgressGraphAnalysis analyze() {
    if (!hasWorkouts || weeklyVolumes.length < 2) {
      return const ProgressGraphAnalysis(hasData: false);
    }

    final count = weeklyVolumes.length;
    if (weeklyVolumes.any((volume) => !volume.isFinite || volume < 0)) {
      return const ProgressGraphAnalysis(hasData: false);
    }

    final meanX = (count - 1) / 2;
    final meanY = weeklyVolumes.reduce((a, b) => a + b) / count;
    var covariance = 0.0;
    var variance = 0.0;
    for (var index = 0; index < count; index++) {
      final distance = index - meanX;
      covariance += distance * (weeklyVolumes[index] - meanY);
      variance += distance * distance;
    }

    final weeklyChange = variance == 0 ? 0.0 : covariance / variance;
    final intercept = meanY - weeklyChange * meanX;
    final nextWeekVolume = intercept + weeklyChange * count;
    if (!weeklyChange.isFinite ||
        !intercept.isFinite ||
        !nextWeekVolume.isFinite) {
      return const ProgressGraphAnalysis(hasData: false);
    }
    return ProgressGraphAnalysis(
      hasData: true,
      weeklyChange: weeklyChange,
      nextWeekVolume: nextWeekVolume < 0 ? 0 : nextWeekVolume,
    );
  }

  static DateTime _weekStart(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  static DateTime _addCalendarDays(DateTime date, int days) {
    final utcDate = DateTime.utc(date.year, date.month, date.day);
    final shifted = utcDate.add(Duration(days: days));
    return DateTime(shifted.year, shifted.month, shifted.day);
  }

  static String _formatDate(DateTime date) => '${date.month}/${date.day}';

  static String _formatVolume(double volume) => volume == volume.roundToDouble()
      ? volume.toInt().toString()
      : volume.toStringAsFixed(1);
}

class ProgressGraphAnalysis {
  const ProgressGraphAnalysis({
    required this.hasData,
    this.weeklyChange = 0,
    this.nextWeekVolume = 0,
  });

  final bool hasData;
  final double weeklyChange;
  final double nextWeekVolume;

  String get trend {
    if (weeklyChange > 1) return 'Increasing';
    if (weeklyChange < -1) return 'Decreasing';
    return 'Stable';
  }
}

class ProgressPresenter {
  ProgressPresenter({ProgressModel? model, FriendRepository? friendRepository})
    : _model = model ?? ProgressModel(),
      _friendRepository = friendRepository ?? FriendRepository();

  final ProgressModel _model;
  final FriendRepository _friendRepository;

  String? get currentUid => FirebaseAuth.instance.currentUser?.uid;

  Stream<ProgressChartData> watchChart() {
    final today = DateTime.now();
    return _model
        .watchWeeklyVolume(today: today)
        .map(
          (weeks) => ProgressChartData.fromWeeklyVolumes(weeks, today: today),
        );
  }

  Stream<List<FriendUser>> watchFriends() {
    final uid = currentUid;
    if (uid == null) return Stream.value(const []);
    return _friendRepository
        .watchFriendIds(uid)
        .asyncMap(_friendRepository.getUsers);
  }

  String buildShareSummary(ProgressChartData chart) {
    if (!chart.hasWorkouts) {
      return 'I haven\'t logged any workouts in the last five weeks yet.';
    }

    final weeklyVolumes = [
      for (
        var index = 0;
        index < chart.weekLabels.length && index < chart.weeklyVolumes.length;
        index++
      )
        '${chart.weekLabels[index]}: ${_formatVolume(chart.weeklyVolumes[index])} lbs',
    ];
    return 'My workout volume over the last five weeks:\n'
        '${weeklyVolumes.join('\n')}';
  }

  Future<String?> shareWithFriends(
    ProgressChartData chart,
    Iterable<String> recipientUids, {
    required String message,
    required Uint8List graphImage,
  }) async {
    final uid = currentUid;
    if (uid == null) return 'Please sign in to share your progress.';

    final recipients = recipientUids.toSet();
    if (recipients.isEmpty) return 'Select at least one friend.';
    if (recipients.contains(uid)) {
      return 'You cannot share progress with yourself.';
    }
    final trimmedMessage = message.trim();
    if (trimmedMessage.length > 500) {
      return 'The progress message is too long.';
    }
    if (graphImage.isEmpty || graphImage.length > 700 * 1024) {
      return 'Could not share the graph image. Please try again.';
    }

    try {
      final friendIds = await _friendRepository.watchFriendIds(uid).first;
      if (!friendIds.containsAll(recipients)) {
        return 'You can only share with your current friends.';
      }

      final sender = await _friendRepository.getUsers([uid]);
      if (sender.isEmpty) return 'Set up your profile before sharing.';

      await _model.shareWithFriends(
        senderUid: uid,
        senderName: sender.first.displayName,
        recipientUids: recipients,
        summary: buildShareSummary(chart),
        message: trimmedMessage,
        graphImage: graphImage,
      );
      return null;
    } on FirebaseException catch (error) {
      return error.message ?? 'Could not share progress. Try again.';
    }
  }

  String _formatVolume(double volume) => volume == volume.roundToDouble()
      ? volume.toInt().toString()
      : volume.toStringAsFixed(1);
}
