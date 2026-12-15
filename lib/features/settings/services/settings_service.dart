import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/network_exceptions.dart';
import '../models/settings_model.dart';

/// Persists application settings locally (in-memory fallback) and synchronizes
/// authenticated user preferences with the Cadence AI Dart backend and MongoDB
/// via `GET` / `PATCH /api/v1/users/me/preferences`.
class SettingsService {
  SettingsService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;
  SettingsModel _localCache = const SettingsModel();

  Future<SettingsModel> loadSettings({String? accessToken}) async {
    if (accessToken == null || accessToken.trim().isEmpty) {
      return _localCache;
    }

    final response = await _apiClient.get(
      ApiEndpoints.userPreferences,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = _extractData(response);
    _localCache = SettingsModel.fromMap(data);
    return _localCache;
  }

  Future<SettingsModel> saveSettings(
    SettingsModel settings, {
    String? accessToken,
    Map<String, dynamic>? partialBackendPayload,
  }) async {
    _localCache = settings;
    if (accessToken == null || accessToken.trim().isEmpty) {
      return _localCache;
    }

    final body =
        partialBackendPayload ?? settings.toBackendPreferencesPayload();
    if (body.isEmpty) {
      return _localCache;
    }

    final response = await _apiClient.patch(
      ApiEndpoints.userPreferences,
      body: body,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = _extractData(response);
    _localCache = SettingsModel.fromMap(data);
    return _localCache;
  }

  /// Clears authenticated user's persisted listening history in MongoDB
  /// (`DELETE /api/v1/users/me/privacy/listening-history`).
  Future<int> clearListeningHistory({required String accessToken}) async {
    final response = await _apiClient.delete(
      ApiEndpoints.userClearListeningHistory,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractClearedCount(response);
  }

  /// Clears authenticated user's persisted recent searches in MongoDB
  /// (`DELETE /api/v1/users/me/privacy/search-history`).
  Future<int> clearSearchHistory({required String accessToken}) async {
    final response = await _apiClient.delete(
      ApiEndpoints.userClearSearchHistory,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractClearedCount(response);
  }

  static int _extractClearedCount(Map<String, dynamic> response) {
    final data = response['data'];
    final raw = data is Map ? data['clearedCount'] : response['clearedCount'];
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    return 0;
  }

  static Map<String, dynamic> _extractData(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    if (response.containsKey('darkMode') ||
        response.containsKey('preferredLanguage')) {
      return response;
    }
    throw const NetworkException(
      'Malformed preferences response returned by server.',
    );
  }
}
