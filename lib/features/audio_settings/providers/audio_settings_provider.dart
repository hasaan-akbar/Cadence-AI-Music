import 'package:flutter/foundation.dart';

import '../models/audio_settings_model.dart';
import '../repositories/audio_settings_repository.dart';

/// State provider for audio quality, crossfade, and equalizer settings.
class AudioSettingsProvider extends ChangeNotifier {
  AudioSettingsProvider({AudioSettingsRepository? repository})
    : _repository = repository ?? AudioSettingsRepository();

  final AudioSettingsRepository _repository;

  AudioSettingsModel _settings = const AudioSettingsModel();

  AudioSettingsModel get settings => _settings;

  Future<void> load() async {
    _settings = await _repository.getSettings();
    notifyListeners();
  }

  Future<void> update(AudioSettingsModel newSettings) async {
    _settings = newSettings;
    notifyListeners();
    await _repository.updateSettings(newSettings);
  }
}
