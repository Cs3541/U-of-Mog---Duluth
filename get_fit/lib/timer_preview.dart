import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'models/exercise_model.dart';
import 'views/workout_logging_screen.dart';

/// Debug entry point for trying the workout logger without the main app's
/// unfinished progress screen.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const TimerPreviewApp());
}

class TimerPreviewApp extends StatelessWidget {
  const TimerPreviewApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Get Fit Timer Preview',
    theme: ThemeData(primarySwatch: Colors.green),
    home: WorkoutLoggingScreen(
      workoutName: 'Timer preview',
      initialExercises: [
        ExerciseLog(exerciseName: 'Bench Press', sets: 1, reps: 8, weight: 100),
      ],
      initialCompleted: [false],
    ),
  );
}
