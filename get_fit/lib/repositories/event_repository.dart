
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/event_model.dart';

class EventRepository {

  // Connect to the events collection in Firebase
  final CollectionReference<Map<String, dynamic>> _col =
      FirebaseFirestore.instance.collection('events');

  // Only request events the signed-in user is allowed to see.
  Stream<List<Event>> watchEvents(String uid) {
    return _col
        .where(
          Filter.or(
            Filter('isPublic', isEqualTo: true),
            Filter('ownerUid', isEqualTo: uid),
            Filter('invitedUids', arrayContains: uid),
          ),
        )
        .snapshots()
        .map((snapshot) {
      final events = snapshot.docs.map(Event.fromDoc).toList()
        ..sort((a, b) => a.date.compareTo(b.date));
      return events;
    });
  }

  // Add a new event
  Future<void> add(Event event) {
    return _col.add(event.toMap());
  }

  // Restore an event using its original ID (Undo)
  Future<void> restore(Event event) {
    return _col.doc(event.id).set(event.toMap());
  }

  // Delete an event
  Future<void> delete(String id) {
    return _col.doc(id).delete();
  }

  Future<void> setGoing(String eventId, String uid, bool going) {
    return _col.doc(eventId).update({
      'attendingUids': going
          ? FieldValue.arrayUnion([uid])
          : FieldValue.arrayRemove([uid]),
    });
  }
}
