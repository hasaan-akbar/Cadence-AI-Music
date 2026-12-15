import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// REST API client for strictly authenticated `/api/v1/social-sync/*` routes.
class SocialSyncService {
  SocialSyncService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Map<String, String> _headers(String accessToken) => <String, String>{
    'Authorization': 'Bearer ${accessToken.trim()}',
  };

  Future<Map<String, dynamic>> fetchOverview({
    required String accessToken,
  }) async {
    final res = await _apiClient.get(
      ApiEndpoints.socialSyncOverview,
      headers: _headers(accessToken),
    );
    return _unwrapData(res);
  }

  Future<Map<String, dynamic>> createSession({
    required String accessToken,
    required String title,
    String? trackId,
    String? playlistId,
  }) async {
    final res = await _apiClient.post(
      ApiEndpoints.socialSyncSessions,
      headers: _headers(accessToken),
      body: <String, dynamic>{
        'title': title.trim(),
        if (trackId != null && trackId.trim().isNotEmpty)
          'trackId': trackId.trim(),
        if (playlistId != null && playlistId.trim().isNotEmpty)
          'playlistId': playlistId.trim(),
      },
    );
    return _unwrapData(res);
  }

  Future<Map<String, dynamic>> joinSession({
    required String accessToken,
    required String inviteCode,
  }) async {
    final res = await _apiClient.post(
      ApiEndpoints.socialSyncJoin,
      headers: _headers(accessToken),
      body: <String, dynamic>{'inviteCode': inviteCode.trim().toUpperCase()},
    );
    return _unwrapData(res);
  }

  Future<Map<String, dynamic>> fetchSession({
    required String accessToken,
    required String sessionId,
  }) async {
    final res = await _apiClient.get(
      ApiEndpoints.socialSyncSession(sessionId),
      headers: _headers(accessToken),
    );
    return _unwrapData(res);
  }

  Future<Map<String, dynamic>> updatePlayback({
    required String accessToken,
    required String sessionId,
    String? trackId,
    int? positionSeconds,
    bool? isPlaying,
  }) async {
    final res = await _apiClient.patch(
      ApiEndpoints.socialSyncPlayback(sessionId),
      headers: _headers(accessToken),
      body: <String, dynamic>{
        if (trackId != null && trackId.trim().isNotEmpty)
          'trackId': trackId.trim(),
        'positionSeconds': ?positionSeconds,
        'isPlaying': ?isPlaying,
      },
    );
    return _unwrapData(res);
  }

  Future<Map<String, dynamic>> leaveSession({
    required String accessToken,
    required String sessionId,
  }) async {
    final res = await _apiClient.post(
      ApiEndpoints.socialSyncLeave(sessionId),
      headers: _headers(accessToken),
    );
    return _unwrapData(res);
  }

  Future<Map<String, dynamic>> endSession({
    required String accessToken,
    required String sessionId,
  }) async {
    final res = await _apiClient.delete(
      ApiEndpoints.socialSyncSession(sessionId),
      headers: _headers(accessToken),
    );
    return _unwrapData(res);
  }

  static Map<String, dynamic> _unwrapData(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return response;
  }
}
