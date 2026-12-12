import 'dart:typed_data';

import '../models/playlist_model.dart';
import '../services/playlist_service.dart';

/// Repository coordinating Playlists Hub retrieval and CRUD operations via the
/// Dart backend REST API.
class PlaylistRepository {
  PlaylistRepository({PlaylistService? service})
    : _service = service ?? PlaylistService();

  final PlaylistService _service;

  Future<PlaylistsHubPayload> fetchPlaylistsHub({
    PlaylistsFilter filter = PlaylistsFilter.all,
    PlaylistsSort sort = PlaylistsSort.recent,
    String query = '',
    int limit = 50,
    String? accessToken,
  }) async {
    final data = await _service.fetchPlaylistsHub(
      filter: filter.apiValue,
      sort: sort.apiValue,
      query: query,
      limit: limit,
      accessToken: accessToken,
    );
    return PlaylistsHubPayload.fromMap(data);
  }

  Future<PlaylistCoverUploadResult> uploadPlaylistCover({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    required String accessToken,
  }) async {
    final data = await _service.uploadPlaylistCover(
      fileName: fileName,
      mimeType: mimeType,
      bytes: bytes,
      accessToken: accessToken,
    );
    return PlaylistCoverUploadResult.fromMap(data);
  }

  Future<PlaylistModel> createPlaylist({
    required String name,
    String? description,
    String visibility = 'private',
    List<String> trackIds = const <String>[],
    String? artworkUrl,
    String? artworkMediaId,
    bool isAiGenerated = false,
    required String accessToken,
  }) async {
    final data = await _service.createPlaylist(
      name: name,
      description: description,
      visibility: visibility,
      trackIds: trackIds,
      artworkUrl: artworkUrl,
      artworkMediaId: artworkMediaId,
      isAiGenerated: isAiGenerated,
      accessToken: accessToken,
    );
    return PlaylistModel.fromMap(data);
  }

  Future<void> deletePlaylist({
    required String playlistId,
    required String accessToken,
  }) async {
    await _service.deletePlaylist(
      playlistId: playlistId,
      accessToken: accessToken,
    );
  }

  Future<PlaylistDetailsPayload> fetchPlaylistDetails(
    String playlistId, {
    String? accessToken,
  }) async {
    final data = await _service.fetchPlaylistDetails(
      playlistId,
      accessToken: accessToken,
    );
    return PlaylistDetailsPayload.fromMap(data);
  }

  Future<PlaylistDetailsPayload> updatePlaylist({
    required String playlistId,
    String? name,
    bool includeDescription = false,
    String? description,
    String? visibility,
    bool includeArtworkUrl = false,
    String? artworkUrl,
    String? artworkMediaId,
    List<String>? trackIds,
    required String accessToken,
  }) async {
    final data = await _service.updatePlaylist(
      playlistId: playlistId,
      name: name,
      includeDescription: includeDescription,
      description: description,
      visibility: visibility,
      includeArtworkUrl: includeArtworkUrl,
      artworkUrl: artworkUrl,
      artworkMediaId: artworkMediaId,
      trackIds: trackIds,
      accessToken: accessToken,
    );
    return PlaylistDetailsPayload.fromMap(data);
  }

  Future<PlaylistDetailsPayload> addTrackToPlaylist({
    required String playlistId,
    required String trackId,
    required String accessToken,
  }) async {
    final data = await _service.addTrackToPlaylist(
      playlistId: playlistId,
      trackId: trackId,
      accessToken: accessToken,
    );
    return PlaylistDetailsPayload.fromMap(data);
  }

  Future<PlaylistDetailsPayload> removeTrackFromPlaylist({
    required String playlistId,
    required String trackId,
    required String accessToken,
  }) async {
    final data = await _service.removeTrackFromPlaylist(
      playlistId: playlistId,
      trackId: trackId,
      accessToken: accessToken,
    );
    return PlaylistDetailsPayload.fromMap(data);
  }

  Future<List<PlaylistTrackItem>> searchCatalogTracks({
    required String query,
    int limit = 20,
    String? accessToken,
  }) async {
    final raw = await _service.searchCatalogTracks(
      query: query,
      limit: limit,
      accessToken: accessToken,
    );
    return raw.map(PlaylistTrackItem.fromMap).toList(growable: false);
  }

  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) {
    return _service.toggleTrackLike(trackId: trackId, accessToken: accessToken);
  }

  Future<void> recordTrackPlay({
    required String trackId,
    required String accessToken,
  }) {
    return _service.recordTrackPlay(trackId: trackId, accessToken: accessToken);
  }

  Future<PlaylistModel?> getPlaylist(
    String playlistId, {
    String? accessToken,
  }) async {
    final details = await fetchPlaylistDetails(
      playlistId,
      accessToken: accessToken,
    );
    return details.playlist;
  }

  Future<void> savePlaylist(PlaylistModel playlist, {String? accessToken}) {
    return _service.savePlaylist(
      playlist.id,
      playlist.toMap(),
      accessToken: accessToken,
    );
  }
}
