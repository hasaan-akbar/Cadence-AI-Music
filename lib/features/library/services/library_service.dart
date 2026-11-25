import '../../../core/services/firestore_service.dart';

/// Handles Firestore operations for the user's saved songs and albums.
class LibraryService {
  LibraryService({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  final FirestoreService _firestoreService;

  FirestoreService get firestore => _firestoreService;

  Future<List<Map<String, dynamic>>> fetchSavedItems(String userId) async {
    return const <Map<String, dynamic>>[];
  }
}
