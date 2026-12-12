import 'dart:convert';
import 'dart:typed_data';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// REST API service for Cadence AI Playlists endpoints (`/api/v1/playlists`).
class PlaylistService {
  PlaylistService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches the Playlists Hub payload (`GET /api/v1/playlists`).
  ///
  /// Includes an `Authorization: Bearer <token>` header when [accessToken] is
  /// provided so the user's personal playlists are included alongside curated
  /// public playlists.
  Future<Map<String, dynamic>> fetchPlaylistsHub({
    String filter = 'all',
    String sort = 'recent',
    String query = '',
    int limit = 50,
    String? accessToken,
  }) async {
    final params = <String, String>{
      'filter': filter,
      'sort': sort,
      'limit': limit.toString(),
      if (query.trim().isNotEmpty) 'q': query.trim(),
    };

    final response = await _apiClient.get(
      ApiEndpoints.playlists,
      queryParameters: params,
      headers: accessToken != null && accessToken.isNotEmpty
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
    return _unwrapData(response);
  }

  /// Uploads playlist cover artwork bytes to MongoDB GridFS
  /// (`POST /api/v1/media/upload`).
  Future<Map<String, dynamic>> uploadPlaylistCover({
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.mediaUpload,
      body: <String, dynamic>{
        'fileName': fileName,
        'mimeType': mimeType,
        'purpose': 'playlist_cover',
        'dataBase64': base64Encode(bytes),
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Creates a new user-owned playlist (`POST /api/v1/playlists`).
  Future<Map<String, dynamic>> createPlaylist({
    required String name,
    String? description,
    String visibility = 'private',
    List<String> trackIds = const <String>[],
    String? artworkUrl,
    String? artworkMediaId,
    bool isAiGenerated = false,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.playlists,
      body: <String, dynamic>{
        'name': name,
        if (description != null && description.trim().isNotEmpty)
          'description': description.trim(),
        'visibility': visibility,
        'trackIds': trackIds,
        if (artworkUrl != null && artworkUrl.trim().isNotEmpty)
          'artworkUrl': artworkUrl.trim(),
        if (artworkMediaId != null && artworkMediaId.trim().isNotEmpty)
          'artworkMediaId': artworkMediaId.trim(),
        'isAiGenerated': isAiGenerated,
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Deletes an owned playlist (`DELETE /api/v1/playlists/<playlistId>`).
  Future<Map<String, dynamic>> deletePlaylist({
    required String playlistId,
    required String accessToken,
  }) async {
    final response = await _apiClient.delete(
      ApiEndpoints.playlistItem(playlistId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Fetches a single playlist with its ordered tracks (`GET /api/v1/playlists/<playlistId>`).
  Future<Map<String, dynamic>> fetchPlaylistDetails(
    String playlistId, {
    String? accessToken,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.playlistItem(playlistId),
      headers: accessToken != null && accessToken.isNotEmpty
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
    return _unwrapData(response);
  }

  /// Updates an owned playlist's metadata or track order (`PATCH /api/v1/playlists/<playlistId>`).
  Future<Map<String, dynamic>> updatePlaylist({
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
    final body = <String, dynamic>{
      'name': ?name,
      if (includeDescription) 'description': description ?? '',
      'visibility': ?visibility,
      if (includeArtworkUrl) 'artworkUrl': artworkUrl ?? '',
      'artworkMediaId': ?artworkMediaId,
      'trackIds': ?trackIds,
    };

    final response = await _apiClient.patch(
      ApiEndpoints.playlistItem(playlistId),
      body: body,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Adds a canonical track to an owned playlist (`POST /api/v1/playlists/<playlistId>/tracks`).
  Future<Map<String, dynamic>> addTrackToPlaylist({
    required String playlistId,
    required String trackId,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.playlistTracks(playlistId),
      body: <String, dynamic>{'trackId': trackId},
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Removes a track from an owned playlist (`DELETE /api/v1/playlists/<playlistId>/tracks/<trackId>`).
  Future<Map<String, dynamic>> removeTrackFromPlaylist({
    required String playlistId,
    required String trackId,
    required String accessToken,
  }) async {
    final response = await _apiClient.delete(
      ApiEndpoints.playlistTrackItem(playlistId, trackId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Searches canonical catalogue tracks to add to a playlist (`GET /api/v1/search?type=tracks`).
  Future<List<Map<String, dynamic>>> searchCatalogTracks({
    required String query,
    int limit = 20,
    String? accessToken,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.search,
      queryParameters: <String, String>{
        'q': query.trim(),
        'type': 'tracks',
        'limit': limit.toString(),
      },
      headers: accessToken != null && accessToken.isNotEmpty
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
    final data = _unwrapData(response);
    final results = data['results'];
    final tracksRaw = results is Map<String, dynamic>
        ? results['tracks']
        : data['tracks'];
    if (tracksRaw is List) {
      return tracksRaw.whereType<Map<String, dynamic>>().toList(
        growable: false,
      );
    }
    return const <Map<String, dynamic>>[];
  }

  /// Toggles liked status for a track (`POST /api/v1/home/tracks/<trackId>/like`).
  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.homeTrackLike(trackId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = _unwrapData(response);
    return data['isLiked'] as bool? ?? false;
  }

  /// Records a track play in listening history (`POST /api/v1/home/recently-played`).
  Future<void> recordTrackPlay({
    required String trackId,
    required String accessToken,
  }) async {
    await _apiClient.post(
      ApiEndpoints.homeRecentlyPlayed,
      body: <String, dynamic>{'trackId': trackId, 'source': 'playlist_details'},
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Fetches a single playlist document (`GET /api/v1/playlists/<playlistId>`).
  Future<Map<String, dynamic>?> fetchPlaylist(
    String playlistId, {
    String? accessToken,
  }) async {
    return fetchPlaylistDetails(playlistId, accessToken: accessToken);
  }

  /// Persists playlist updates via the backend API.
  Future<void> savePlaylist(
    String playlistId,
    Map<String, dynamic> data, {
    String? accessToken,
  }) async {
    await _apiClient.put(
      ApiEndpoints.playlistItem(playlistId),
      body: data,
      headers: accessToken != null && accessToken.isNotEmpty
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
  }

  Map<String, dynamic> _unwrapData(Map<String, dynamic> envelope) {
    final data = envelope['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    return envelope;
  }
}
