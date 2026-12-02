import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class Workout {
  static const Map<String, List<String>> musclesByGroup = {
    'Chest': ['Pectorals', 'Upper chest', 'Lower chest'],
    'Back': ['Lats', 'Traps', 'Rhomboids', 'Lower back'],
    'Shoulders': ['Front delts', 'Side delts', 'Rear delts'],
    'Arms': ['Biceps', 'Triceps', 'Forearms'],
    'Legs': ['Quadriceps', 'Hamstrings', 'Glutes', 'Calves'],
    'Core': ['Abdominals', 'Obliques'],
    'Full Body': ['Full body'],
  };

  final String? id;
  final String? workoutName;
  final String? muscleGroup; 
  final String? userID;

  Workout({
    this.id,
    required this.workoutName,
    required this.muscleGroup,
    this.userID,
  });

  static CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('workouts');

  static String _requireUser() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('User not authenticated');
    }
    return user.uid;
  }

  static Future<List<Workout>> loadWorkouts() async {
    final uid = _requireUser();

    final snapshot = await _col.where('userID', isEqualTo: uid).get();

    return snapshot.docs.map((doc) {
      final data = doc.data();
      return Workout(
        id: doc.id,
        workoutName: data['workoutName'] as String?,
        muscleGroup: data['muscleGroup'] as String?,
        userID: data['userID'] as String?,
      );
    }).toList();
  }

  /// Saves the workout and returns the new document's id.
  static Future<String> addWorkout(Workout workout) async {
    final uid = _requireUser();

    final docRef = await _col.add({
      'workoutName': workout.workoutName,
      'muscleGroup': workout.muscleGroup,
      'userID': uid,
    });
    return docRef.id;
  }

  static Future<void> deleteWorkout(String workoutId) async {
    final uid = _requireUser();
    await _col.doc(workoutId).delete();
  }
}
