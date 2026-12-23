import '../../../shared/enums/music_language.dart';

/// Client-side projection of the user's personalization and privacy settings
/// derived from existing [SettingsProvider] state without duplicating storage
/// (Phase 7.1).
class UserPreferenceContextModel {
  const UserPreferenceContextModel({
    this.preferredLanguage = MusicLanguage.english,
    this.favoriteGenres = const <String>[],
    this.aiCopilotEnabled = true,
    this.personalizationEnabled = true,
    this.privateSession = false,
    this.saveListeningHistory = true,
  });

  final MusicLanguage preferredLanguage;
  final List<String> favoriteGenres;
  final bool aiCopilotEnabled;
  final bool personalizationEnabled;
  final bool privateSession;
  final bool saveListeningHistory;

  bool get canPersonalize => personalizationEnabled && !privateSession;

  Map<String, dynamic> toApiJson() {
    return <String, dynamic>{
      'preferredLanguage': preferredLanguage.code,
      'aiCopilotEnabled': aiCopilotEnabled,
      'personalizationEnabled': personalizationEnabled,
      'privateSession': privateSession,
      'saveListeningHistory': saveListeningHistory,
      if (canPersonalize && favoriteGenres.isNotEmpty)
        'favoriteGenres': favoriteGenres.take(8).toList(growable: false),
    };
  }
}
