import '../models/settings_model.dart';
import '../services/settings_service.dart';

/// Repository coordinating application settings reads and MongoDB preference
/// synchronization through [SettingsService].
class SettingsRepository {
  SettingsRepository({SettingsService? service})
    : _service = service ?? SettingsService();

  final SettingsService _service;

  Future<SettingsModel> getSettings({String? accessToken}) {
    return _service.loadSettings(accessToken: accessToken);
  }

  Future<SettingsModel> saveSettings(
    SettingsModel settings, {
    String? accessToken,
    Map<String, dynamic>? partialBackendPayload,
  }) {
    return _service.saveSettings(
      settings,
      accessToken: accessToken,
      partialBackendPayload: partialBackendPayload,
    );
  }

  Future<int> clearListeningHistory({required String accessToken}) {
    return _service.clearListeningHistory(accessToken: accessToken);
  }

  Future<int> clearSearchHistory({required String accessToken}) {
    return _service.clearSearchHistory(accessToken: accessToken);
  }
}
