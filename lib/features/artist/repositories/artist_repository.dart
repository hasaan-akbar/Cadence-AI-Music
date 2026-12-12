import '../models/artist_model.dart';
import '../services/artist_service.dart';

/// Repository managing artist profile retrieval and follow/like/play mutations.
class ArtistRepository {
  ArtistRepository({ArtistService? service})
    : _service = service ?? ArtistService();

  final ArtistService _service;

  Future<ArtistProfilePayload?> getArtistProfile(
    String artistId, {
    String? accessToken,
  }) async {
    final response = await _service.fetchArtist(
      artistId,
      accessToken: accessToken,
    );
    if (response == null) return null;
    return ArtistProfilePayload.fromResponse(response);
  }

  Future<ArtistModel?> getArtist(String artistId, {String? accessToken}) async {
    final payload = await getArtistProfile(artistId, accessToken: accessToken);
    return payload?.artist;
  }

  Future<ArtistDiscographyPayload?> getArtistDiscography(
    String artistId, {
    String? accessToken,
    String type = 'all',
    String sort = 'latest',
    String? query,
    int page = 1,
    int limit = 20,
  }) async {
    final response = await _service.fetchArtistDiscography(
      artistId,
      accessToken: accessToken,
      type: type,
      sort: sort,
      query: query,
      page: page,
      limit: limit,
    );
    if (response == null) return null;
    return ArtistDiscographyPayload.fromResponse(response);
  }

  Future<bool> toggleSavedAlbum({
    required String albumId,
    required String accessToken,
  }) {
    return _service.toggleSavedAlbum(
      albumId: albumId,
      accessToken: accessToken,
    );
  }

  Future<bool> toggleFollowArtist({
    required String artistId,
    required String accessToken,
  }) {
    return _service.toggleFollowArtist(
      artistId: artistId,
      accessToken: accessToken,
    );
  }

  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) {
    return _service.toggleTrackLike(trackId: trackId, accessToken: accessToken);
  }

  Future<void> recordPlay({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 30,
  }) {
    return _service.recordPlay(
      trackId: trackId,
      accessToken: accessToken,
      listenedSeconds: listenedSeconds,
    );
  }
}
