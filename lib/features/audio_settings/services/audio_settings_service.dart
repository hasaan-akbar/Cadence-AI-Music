import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../models/audio_settings_model.dart';

/// Persists and loads audio engine preferences through the canonical backend
/// user preferences endpoint (`/api/v1/users/me/preferences`), avoiding
/// duplicate settings storage (SRS FR-AUDIO-01, FR-SET-01, US-13).
class AudioSettingsService {
  AudioSettingsService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Reads the authenticated user's `preferences.audio` subdocument from the
  /// Dart backend.
  Future<AudioSettingsModel> loadSettings({String? accessToken}) async {
    if (accessToken == null || accessToken.isEmpty) {
      return AudioSettingsModel.defaults;
    }
    final response = await _apiClient.get(
      ApiEndpoints.userPreferences,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractAudioSettings(response);
  }

  /// Persists updated audio preferences under canonical `users.preferences.audio`
  /// via `PATCH /api/v1/users/me/preferences`.
  Future<AudioSettingsModel> saveSettings(
    AudioSettingsModel settings, {
    String? accessToken,
  }) async {
    if (accessToken == null || accessToken.isEmpty) {
      return settings;
    }
    final response = await _apiClient.patch(
      ApiEndpoints.userPreferences,
      body: <String, dynamic>{'audio': settings.toMap()},
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractAudioSettings(response, fallback: settings);
  }

  AudioSettingsModel _extractAudioSettings(
    Map<String, dynamic> envelope, {
    AudioSettingsModel fallback = AudioSettingsModel.defaults,
  }) {
    final data = envelope['data'];
    final root = data is Map ? Map<String, dynamic>.from(data) : envelope;
    final rawAudio = root['audio'];
    if (rawAudio is Map) {
      return AudioSettingsModel.fromMap(Map<String, dynamic>.from(rawAudio));
    }
    return fallback;
  }
}
