/// Service contract for persistence and retrieval of track lyrics.
///
/// Pending integration with the custom Dart backend and MongoDB.
class LyricsService {
  const LyricsService();

  Future<Map<String, dynamic>?> fetchLyrics(String trackId) async {
    throw UnimplementedError(
      'LyricsService.fetchLyrics requires Dart backend and MongoDB integration.',
    );
  }
}
