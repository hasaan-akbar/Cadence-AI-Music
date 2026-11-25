import '../models/settings_model.dart';

/// Persists application settings locally and syncs preferences.
class SettingsService {
  const SettingsService();

  Future<SettingsModel> loadSettings() async {
    return const SettingsModel();
  }

  Future<void> saveSettings(SettingsModel settings) async {}
}
