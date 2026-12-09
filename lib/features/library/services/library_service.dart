/// Service contract for the user's saved songs and albums.
///
/// Pending integration with the custom Dart backend and MongoDB.
class LibraryService {
  const LibraryService();

  Future<List<Map<String, dynamic>>> fetchSavedItems(String userId) async {
    throw UnimplementedError(
      'LibraryService.fetchSavedItems requires Dart backend and MongoDB '
      'integration.',
    );
  }
}
