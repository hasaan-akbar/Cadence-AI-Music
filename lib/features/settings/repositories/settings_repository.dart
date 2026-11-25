import '../models/settings_model.dart';
import '../services/settings_service.dart';

/// Repository managing application settings.
class SettingsRepository {
  SettingsRepository({SettingsService? service})
    : _service = service ?? const SettingsService();

  final SettingsService _service;

  Future<SettingsModel> getSettings() => _service.loadSettings();

  Future<void> saveSettings(SettingsModel settings) =>
      _service.saveSettings(settings);
}
