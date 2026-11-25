import '../models/audio_settings_model.dart';
import '../services/audio_settings_service.dart';

/// Repository managing audio quality and equalizer configuration.
class AudioSettingsRepository {
  AudioSettingsRepository({AudioSettingsService? service})
    : _service = service ?? const AudioSettingsService();

  final AudioSettingsService _service;

  Future<AudioSettingsModel> getSettings() => _service.loadSettings();

  Future<void> updateSettings(AudioSettingsModel settings) =>
      _service.saveSettings(settings);
}
