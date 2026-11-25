import '../models/audio_settings_model.dart';

/// Persists and applies audio engine quality and equalizer parameters.
class AudioSettingsService {
  const AudioSettingsService();

  Future<AudioSettingsModel> loadSettings() async {
    return const AudioSettingsModel();
  }

  Future<void> saveSettings(AudioSettingsModel settings) async {}
}
