import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/network_exceptions.dart';

/// REST API service for Cadence AI Lyrics endpoints (`/api/v1/lyrics`).
class LyricsService {
  LyricsService({ApiClient? apiClient}) : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches synchronized or static lyrics for [trackId] from the Dart backend
  /// (`GET /api/v1/lyrics/tracks/<trackId>`).
  ///
  /// Returns `null` when the backend responds with HTTP 404 (no lyrics exist
  /// yet for this track). Network and authentication errors are rethrown so the
  /// UI can present accurate error/retry or sign-in states.
  Future<Map<String, dynamic>?> fetchLyrics(
    String trackId, {
    String? mode,
    String? accessToken,
  }) async {
    final normalizedId = trackId.trim();
    if (normalizedId.isEmpty) return null;

    try {
      final response = await _apiClient.get(
        ApiEndpoints.trackLyrics(normalizedId),
        queryParameters: (mode != null && mode.trim().isNotEmpty)
            ? <String, String>{'mode': mode.trim()}
            : null,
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

  Map<String, dynamic> _unwrapData(Map<String, dynamic> envelope) {
    final data = envelope['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    return envelope;
  }
}
