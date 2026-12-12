import '../../album/models/album_model.dart';
import '../models/library_item_model.dart';
import '../services/library_service.dart';

/// Repository managing the authenticated user's personal playlists, liked
/// tracks, saved albums, followed artists, and recent listening activity.
class LibraryRepository {
  LibraryRepository({LibraryService? service})
    : _service = service ?? LibraryService();

  final LibraryService _service;

  Future<LibraryOverviewPayload> getLibraryOverview({
    required String accessToken,
    String tab = 'all',
    String sort = 'recent',
    String? query,
    int limit = 50,
  }) async {
    final raw = await _service.fetchLibrary(
      accessToken: accessToken,
      tab: tab,
      sort: sort,
      query: query,
      limit: limit,
    );
    return LibraryOverviewPayload.fromResponse(raw);
  }

  Future<List<LibraryItemModel>> getLibraryItems(
    String accessToken, {
    String tab = 'all',
    String sort = 'recent',
  }) async {
    final raw = await _service.fetchSavedItems(
      accessToken,
      tab: tab,
      sort: sort,
    );
    return raw.map(LibraryItemModel.fromMap).toList(growable: false);
  }

  Future<LikedSongsPayload> getLikedSongs({
    required String accessToken,
    String sort = 'recent',
    String filter = 'all',
    String? genre,
    String? query,
    int limit = 100,
  }) async {
    final raw = await _service.fetchLikedSongs(
      accessToken: accessToken,
      sort: sort,
      filter: filter,
      genre: genre,
      query: query,
      limit: limit,
    );
    return LikedSongsPayload.fromResponse(raw);
  }

  Future<bool> likeTrack({
    required String trackId,
    required String accessToken,
  }) {
    return _service.likeTrack(trackId: trackId, accessToken: accessToken);
  }

  Future<bool> unlikeTrack({
    required String trackId,
    required String accessToken,
  }) {
    return _service.unlikeTrack(trackId: trackId, accessToken: accessToken);
  }

  Future<List<LibraryItemModel>> searchCatalogTracks({
    required String query,
    String? accessToken,
    int limit = 15,
  }) async {
    final raw = await _service.searchCatalogTracks(
      query: query,
      accessToken: accessToken,
      limit: limit,
    );
    return raw
        .map(LibraryItemModel.fromMap)
        .where((item) => item.id.isNotEmpty)
        .toList(growable: false);
  }

  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) {
    return _service.toggleTrackLike(trackId: trackId, accessToken: accessToken);
  }

  Future<SavedAlbumsPayload> getSavedAlbums({
    required String accessToken,
    String sort = 'recent',
    String? genre,
    String? query,
    int limit = 100,
  }) async {
    final raw = await _service.fetchSavedAlbums(
      accessToken: accessToken,
      sort: sort,
      genre: genre,
      query: query,
      limit: limit,
    );
    return SavedAlbumsPayload.fromResponse(raw);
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

  Future<List<AlbumModel>> searchCatalogAlbums({
    required String query,
    String? accessToken,
    int limit = 15,
  }) async {
    final raw = await _service.searchCatalogAlbums(
      query: query,
      accessToken: accessToken,
      limit: limit,
    );
    return raw
        .map(AlbumModel.fromMap)
        .where((album) => album.id.isNotEmpty)
        .toList(growable: false);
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

  Future<bool> toggleFollowedArtist({
    required String artistId,
    required String accessToken,
  }) {
    return _service.toggleFollowedArtist(
      artistId: artistId,
      accessToken: accessToken,
    );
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
