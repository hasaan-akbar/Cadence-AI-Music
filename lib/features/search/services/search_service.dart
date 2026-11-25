import '../../../core/services/firestore_service.dart';

/// Executes catalog search queries against Firestore and AI endpoints.
class SearchService {
  SearchService({FirestoreService? firestoreService})
    : _firestoreService = firestoreService ?? FirestoreService();

  final FirestoreService _firestoreService;

  FirestoreService get firestore => _firestoreService;

  Future<List<Map<String, dynamic>>> queryCatalog(String query) async {
    return const <Map<String, dynamic>>[];
  }
}
