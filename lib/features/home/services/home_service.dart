import '../../../core/services/firestore_service.dart';

/// Fetches home feed sections from Firestore.
class HomeService {
  HomeService({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  final FirestoreService _firestoreService;

  FirestoreService get firestore => _firestoreService;

  Future<List<Map<String, dynamic>>> fetchHomeSections() async {
    return const <Map<String, dynamic>>[];
  }
}
