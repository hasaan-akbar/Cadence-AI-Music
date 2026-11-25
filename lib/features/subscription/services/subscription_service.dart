import '../../../core/constants/firebase_constants.dart';
import '../../../core/services/firestore_service.dart';

/// Handles Firestore persistence for user subscription status.
class SubscriptionService {
  SubscriptionService({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  final FirestoreService _firestoreService;

  Future<Map<String, dynamic>?> fetchSubscription(String userId) async {
    final doc = await _firestoreService.getDocument(
      FirebaseConstants.subscriptionsCollection,
      userId,
    );
    return doc.data();
  }
}
