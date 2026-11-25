import 'package:flutter/foundation.dart';

import '../models/settings_model.dart';
import '../repositories/settings_repository.dart';

/// State provider for general, privacy, security, and storage settings.
class SettingsProvider extends ChangeNotifier {
  SettingsProvider({SettingsRepository? repository})
    : _repository = repository ?? SettingsRepository();

  final SettingsRepository _repository;

  SettingsModel _settings = const SettingsModel();

  SettingsModel get settings => _settings;

  Future<void> load() async {
    _settings = await _repository.getSettings();
    notifyListeners();
  }

  Future<void> update(SettingsModel newSettings) async {
    _settings = newSettings;
    notifyListeners();
    await _repository.saveSettings(newSettings);
  }
}
