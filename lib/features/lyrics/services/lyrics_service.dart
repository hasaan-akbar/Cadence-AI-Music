import '../../../core/constants/firebase_constants.dart';
import '../../../core/services/firestore_service.dart';

/// Handles Firestore persistence and retrieval of track lyrics.
class LyricsService {
  LyricsService({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  final FirestoreService _firestoreService;

  Future<Map<String, dynamic>?> fetchLyrics(String trackId) async {
    final snapshot = await _firestoreService.getDocument(
      FirebaseConstants.lyricsCollection,
      trackId,
    );
    return snapshot.data();
  }
}
