import '../../settings/providers/settings_provider.dart';
import '../models/user_preference_context_model.dart';

/// Read-only adapter that builds a [UserPreferenceContextModel] from the
/// existing [SettingsProvider] without duplicating settings state (Phase 7.1).
class UserPreferenceContextBuilder {
  const UserPreferenceContextBuilder({this.settingsProvider});

  final SettingsProvider? settingsProvider;

  UserPreferenceContextModel build({
    List<String> favoriteGenres = const <String>[],
  }) {
    final settings = settingsProvider?.settings;
    if (settings == null) {
      return UserPreferenceContextModel(favoriteGenres: favoriteGenres);
    }

    return UserPreferenceContextModel(
      preferredLanguage: settings.preferredLanguage,
      favoriteGenres: favoriteGenres,
      aiCopilotEnabled: settings.aiCopilotEnabled,
      personalizationEnabled: settings.personalizationEnabled,
      privateSession: settings.privateSession,
      saveListeningHistory: settings.saveListeningHistory,
    );
  }
}
