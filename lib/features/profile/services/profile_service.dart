import '../../../core/constants/firebase_constants.dart';
import '../../../core/services/firestore_service.dart';

/// Reads and updates user profile documents in Firestore.
class ProfileService {
  ProfileService({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  final FirestoreService _firestoreService;

  Future<Map<String, dynamic>?> fetchProfile(String userId) async {
    final doc = await _firestoreService.getDocument(
      FirebaseConstants.usersCollection,
      userId,
    );
    return doc.data();
  }

  Future<void> updateProfile(String userId, Map<String, dynamic> data) {
    return _firestoreService.setDocument(
      FirebaseConstants.usersCollection,
      userId,
      data,
    );
  }
}
