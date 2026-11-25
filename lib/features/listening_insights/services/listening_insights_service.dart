import '../../../core/constants/firebase_constants.dart';
import '../../../core/services/firestore_service.dart';

/// Fetches user listening analytics from Firestore.
class ListeningInsightsService {
  ListeningInsightsService({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  final FirestoreService _firestoreService;

  Future<Map<String, dynamic>?> fetchInsights(String userId) async {
    final doc = await _firestoreService.getDocument(
      FirebaseConstants.insightsCollection,
      userId,
    );
    return doc.data();
  }
}
