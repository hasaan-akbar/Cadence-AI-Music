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

  /// Saves a user-edited personal lyrics version (`POST /api/v1/lyrics/tracks/<trackId>/versions`).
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

  Map<String, dynamic> _unwrapData(Map<String, dynamic> envelope) {
    final data = envelope['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    return envelope;
  }
}
