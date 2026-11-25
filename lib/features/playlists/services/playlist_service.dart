import '../../../core/constants/firebase_constants.dart';
import '../../../core/services/firestore_service.dart';

/// Handles Firestore operations for playlists.
class PlaylistService {
  PlaylistService({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  final FirestoreService _firestoreService;

  Future<Map<String, dynamic>?> fetchPlaylist(String playlistId) async {
    final doc = await _firestoreService.getDocument(
      FirebaseConstants.playlistsCollection,
      playlistId,
    );
    return doc.data();
  }

  Future<void> savePlaylist(String playlistId, Map<String, dynamic> data) {
    return _firestoreService.setDocument(
      FirebaseConstants.playlistsCollection,
      playlistId,
      data,
    );
  }
}
