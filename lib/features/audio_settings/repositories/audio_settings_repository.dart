import '../models/audio_settings_model.dart';
import '../services/audio_settings_service.dart';

/// Repository managing audio quality and playback preferences backed by the
/// canonical `/api/v1/users/me/preferences` API.
class AudioSettingsRepository {
  AudioSettingsRepository({AudioSettingsService? service})
    : _service = service ?? AudioSettingsService();

  final AudioSettingsService _service;

  Future<AudioSettingsModel> getSettings({String? accessToken}) {
    return _service.loadSettings(accessToken: accessToken);
  }

  Future<AudioSettingsModel> updateSettings(
    AudioSettingsModel settings, {
    String? accessToken,
  }) {
    return _service.saveSettings(settings, accessToken: accessToken);
  }
}
