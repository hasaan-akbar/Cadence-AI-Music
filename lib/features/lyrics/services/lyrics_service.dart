import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/network_exceptions.dart';

/// REST API service for Cadence AI Lyrics endpoints (`/api/v1/lyrics`).
class LyricsService {
  LyricsService({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Requests Urdu ↔ Roman Urdu transliteration via the Dart Shelf backend
  /// (`POST /api/v1/lyrics/transliterate`).
  Future<Map<String, dynamic>> transliterateLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.transliterateLyrics,
      body: payload,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Requests AI original lyrics generation via the Dart Shelf backend
  /// (`POST /api/v1/lyrics/generate`). Uses a 55s receive timeout aligned above
  /// the backend's 45s gateway timeout and Python's 35s middleware timeout.
  Future<Map<String, dynamic>> generateLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.generateLyrics,
      body: payload,
      headers: ApiClient.bearerHeaders(accessToken),
      receiveTimeout: const Duration(seconds: 55),
    );
    return _unwrapData(response);
  }

  /// Requests Stage 10.5 multilingual translation of an eligible lyrics variant
  /// via the Dart Shelf backend (`POST /api/v1/lyrics/translate`).
  Future<Map<String, dynamic>> translateLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.translateLyrics,
      body: payload,
      headers: ApiClient.bearerHeaders(accessToken),
      receiveTimeout: const Duration(seconds: 55),
    );
    return _unwrapData(response);
  }

  /// Requests song identification and authorized lyrics retrieval via the
  /// Dart Shelf backend (`POST /api/v1/lyrics/identify`).
  Future<Map<String, dynamic>> identifyLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.identifyLyrics,
      body: payload,
      headers: ApiClient.bearerHeaders(accessToken),
      receiveTimeout: const Duration(seconds: 40),
    );
    return _unwrapData(response);
  }

  /// Fetches synchronized or static lyrics for [trackId] from the Dart backend
  /// (`GET /api/v1/lyrics/tracks/<trackId>`).
  ///
  /// Returns `null` when the backend responds with HTTP 404 (no lyrics exist
  /// yet for this track). Network and authentication errors are rethrown so the
  /// UI can present accurate error/retry or sign-in states.
  Future<Map<String, dynamic>?> fetchLyrics(
    String trackId, {
    String? mode,
    String? displayLanguage,
    String? accessToken,
  }) async {
    final normalizedId = trackId.trim();
    if (normalizedId.isEmpty) return null;

    final query = <String, String>{
      if (mode != null && mode.trim().isNotEmpty) 'mode': mode.trim(),
      if (displayLanguage != null && displayLanguage.trim().isNotEmpty)
        'displayLanguage': displayLanguage.trim(),
    };

    try {
      final response = await _apiClient.get(
        ApiEndpoints.trackLyrics(normalizedId),
        queryParameters: query.isNotEmpty ? query : null,
        headers: (accessToken != null && accessToken.isNotEmpty)
            ? ApiClient.bearerHeaders(accessToken)
            : null,
      );
      return _unwrapData(response);
    } on NetworkException catch (e) {
      if (e.statusCode == 404) {
        return null;
      }
      rethrow;
    }
  }

  /// Lists all saved shared display-language variants for [trackId]
  /// (`GET /api/v1/lyrics/tracks/<trackId>/variants`).
  Future<List<Map<String, dynamic>>> listTrackVariants({
    required String trackId,
    String? accessToken,
  }) async {
    final normalizedId = trackId.trim();
    if (normalizedId.isEmpty) return const <Map<String, dynamic>>[];
    final response = await _apiClient.get(
      ApiEndpoints.trackLyricsVariants(normalizedId),
      headers: (accessToken != null && accessToken.isNotEmpty)
          ? ApiClient.bearerHeaders(accessToken)
          : null,
    );
    final data = _unwrapData(response);
    final raw = data['variants'];
    if (raw is List) {
      return raw.whereType<Map<String, dynamic>>().toList(growable: false);
    }
    return const <Map<String, dynamic>>[];
  }

  /// Lists personal lyric versions owned by the signed-in user for [trackId]
  /// (`GET /api/v1/lyrics/tracks/<trackId>/versions`).
  Future<List<Map<String, dynamic>>> listPersonalVersions({
    required String trackId,
    required String accessToken,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.trackLyricsVersions(trackId.trim()),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = _unwrapData(response);
    final raw = data['versions'];
    if (raw is List) {
      return raw.whereType<Map<String, dynamic>>().toList(growable: false);
    }
    return const <Map<String, dynamic>>[];
  }

  /// Saves a user-edited personal lyrics version
  /// (`POST /api/v1/lyrics/tracks/<trackId>/versions`).
  Future<Map<String, dynamic>> savePersonalVersion({
    required String trackId,
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.trackLyricsVersions(trackId.trim()),
      body: payload,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Updates an existing user-owned personal lyrics version in place
  /// (`PUT /api/v1/lyrics/tracks/<trackId>/versions/<lyricsId>`).
  Future<Map<String, dynamic>> updatePersonalVersion({
    required String trackId,
    required String lyricsId,
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    final response = await _apiClient.put(
      ApiEndpoints.trackLyricsVersionItem(trackId.trim(), lyricsId.trim()),
      body: payload,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Renames a user-owned personal lyrics version
  /// (`PATCH /api/v1/lyrics/tracks/<trackId>/versions/<lyricsId>`).
  Future<Map<String, dynamic>> renamePersonalVersion({
    required String trackId,
    required String lyricsId,
    required String versionName,
    required String accessToken,
  }) async {
    final response = await _apiClient.patch(
      ApiEndpoints.trackLyricsVersionItem(trackId.trim(), lyricsId.trim()),
      body: <String, dynamic>{'versionName': versionName.trim()},
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  /// Deletes a user-owned personal lyrics version
  /// (`DELETE /api/v1/lyrics/tracks/<trackId>/versions/<lyricsId>`).
  Future<void> deletePersonalVersion({
    required String trackId,
    required String lyricsId,
    required String accessToken,
  }) async {
    await _apiClient.delete(
      ApiEndpoints.trackLyricsVersionItem(trackId.trim(), lyricsId.trim()),
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  // ---------------------------------------------------------------------------
  // Stage 6: Personal Lyrics Library & Editor Persistence (`/api/v1/lyrics`)
  // ---------------------------------------------------------------------------

  Future<Map<String, dynamic>> createUserLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.userLyrics,
      body: payload,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> listUserLyrics({
    required String accessToken,
    int page = 1,
    int limit = 20,
    String? search,
    String sort = 'updated_desc',
    bool favoritesOnly = false,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
      'sort': sort,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      if (favoritesOnly) 'favorites': 'true',
    };
    final response = await _apiClient.get(
      ApiEndpoints.userLyrics,
      queryParameters: query,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> getUserLyricsById({
    required String lyricsId,
    required String accessToken,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.userLyricsItem(lyricsId.trim()),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> updateUserLyrics({
    required String lyricsId,
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    final response = await _apiClient.put(
      ApiEndpoints.userLyricsItem(lyricsId.trim()),
      body: payload,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  Future<void> deleteUserLyrics({
    required String lyricsId,
    required String accessToken,
  }) async {
    await _apiClient.delete(
      ApiEndpoints.userLyricsItem(lyricsId.trim()),
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  Future<Map<String, dynamic>> updateUserLyricsFavorite({
    required String lyricsId,
    required bool isFavorite,
    required String accessToken,
  }) async {
    final response = await _apiClient.patch(
      ApiEndpoints.userLyricsFavorite(lyricsId.trim()),
      body: <String, dynamic>{'is_favorite': isFavorite},
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  Map<String, dynamic> _unwrapData(Map<String, dynamic> envelope) {
    final data = envelope['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    return envelope;
  }
}
