/// Service contract for retrieving artist metadata and discography.
///
/// Pending integration with the custom Dart backend and MongoDB.
class ArtistService {
  const ArtistService();

  Future<Map<String, dynamic>?> fetchArtist(String artistId) async {
    throw UnimplementedError(
      'ArtistService.fetchArtist requires Dart backend and MongoDB integration.',
    );
  }
}
