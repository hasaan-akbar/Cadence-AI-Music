/// Service contract for playlist data operations.
///
/// Pending integration with the custom Dart backend and MongoDB.
class PlaylistService {
  const PlaylistService();

  Future<Map<String, dynamic>?> fetchPlaylist(String playlistId) async {
    throw UnimplementedError(
      'PlaylistService.fetchPlaylist requires Dart backend and MongoDB '
      'integration.',
    );
  }

  Future<void> savePlaylist(
    String playlistId,
    Map<String, dynamic> data,
  ) async {
    throw UnimplementedError(
      'PlaylistService.savePlaylist requires Dart backend and MongoDB '
      'integration.',
    );
  }
}
