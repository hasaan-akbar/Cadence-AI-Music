import '../models/album_model.dart';
import '../services/album_service.dart';

/// Repository coordinating Album Details retrieval and save/like/play mutations.
class AlbumRepository {
  AlbumRepository({AlbumService? service})
    : _service = service ?? AlbumService();

  final AlbumService _service;

  Future<AlbumDetailsPayload?> getAlbumDetails(
    String albumId, {
    String? accessToken,
  }) async {
    final response = await _service.fetchAlbum(
      albumId,
      accessToken: accessToken,
    );
    if (response == null) return null;
    return AlbumDetailsPayload.fromResponse(response);
  }

  Future<AlbumModel?> getAlbum(String albumId, {String? accessToken}) async {
    final payload = await getAlbumDetails(albumId, accessToken: accessToken);
    return payload?.album;
  }

  Future<bool> saveAlbum({
    required String albumId,
    required String accessToken,
  }) {
    return _service.saveAlbum(albumId: albumId, accessToken: accessToken);
  }

  Future<bool> unsaveAlbum({
    required String albumId,
    required String accessToken,
  }) {
    return _service.unsaveAlbum(albumId: albumId, accessToken: accessToken);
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
