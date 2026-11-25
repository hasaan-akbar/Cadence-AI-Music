import '../../../core/constants/firebase_constants.dart';
import '../../../core/services/firestore_service.dart';

/// Retrieves artist metadata and discography from Firestore.
class ArtistService {
  ArtistService({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  final FirestoreService _firestoreService;

  Future<Map<String, dynamic>?> fetchArtist(String artistId) async {
    final doc = await _firestoreService.getDocument(
      FirebaseConstants.artistsCollection,
      artistId,
    );
    return doc.data();
  }
}
