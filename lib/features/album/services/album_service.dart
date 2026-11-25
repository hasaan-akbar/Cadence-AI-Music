import '../../../core/constants/firebase_constants.dart';
import '../../../core/services/firestore_service.dart';

/// Fetches album details from Firestore.
class AlbumService {
  AlbumService({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  final FirestoreService _firestoreService;

  Future<Map<String, dynamic>?> fetchAlbum(String albumId) async {
    final doc = await _firestoreService.getDocument(
      FirebaseConstants.albumsCollection,
      albumId,
    );
    return doc.data();
  }
}
