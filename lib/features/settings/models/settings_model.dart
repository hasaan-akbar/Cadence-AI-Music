import '../../../shared/enums/music_language.dart';

/// Application-level and privacy user preferences synchronized with MongoDB
/// (`GET` / `PATCH /api/v1/users/me/preferences`, SRS FR-SET-01, FR-SET-02,
/// §12.2).
class SettingsModel {
  const SettingsModel({
    this.darkMode = true,
    this.preferredLanguage = MusicLanguage.english,
    this.privateSession = false,
    this.pushNotificationsEnabled = true,
    this.dataSaverMode = false,
    this.wifiOnlyDownloads = true,
    this.aiCopilotEnabled = true,
    this.personalizationEnabled = true,
    this.saveListeningHistory = true,
    this.analyticsEnabled = true,
    this.aiModelTrainingOptIn = false,
  });

  final bool darkMode;
  final MusicLanguage preferredLanguage;
  final bool privateSession;
  final bool pushNotificationsEnabled;
  final bool dataSaverMode;
  final bool wifiOnlyDownloads;
  final bool aiCopilotEnabled;
  final bool personalizationEnabled;
  final bool saveListeningHistory;
  final bool analyticsEnabled;
  final bool aiModelTrainingOptIn;

  SettingsModel copyWith({
    bool? darkMode,
    MusicLanguage? preferredLanguage,
    bool? privateSession,
    bool? pushNotificationsEnabled,
    bool? dataSaverMode,
    bool? wifiOnlyDownloads,
    bool? aiCopilotEnabled,
    bool? personalizationEnabled,
    bool? saveListeningHistory,
    bool? analyticsEnabled,
    bool? aiModelTrainingOptIn,
  }) {
    return SettingsModel(
      darkMode: darkMode ?? this.darkMode,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      privateSession: privateSession ?? this.privateSession,
      pushNotificationsEnabled:
          pushNotificationsEnabled ?? this.pushNotificationsEnabled,
      dataSaverMode: dataSaverMode ?? this.dataSaverMode,
      wifiOnlyDownloads: wifiOnlyDownloads ?? this.wifiOnlyDownloads,
      aiCopilotEnabled: aiCopilotEnabled ?? this.aiCopilotEnabled,
      personalizationEnabled:
          personalizationEnabled ?? this.personalizationEnabled,
      saveListeningHistory: saveListeningHistory ?? this.saveListeningHistory,
      analyticsEnabled: analyticsEnabled ?? this.analyticsEnabled,
      aiModelTrainingOptIn: aiModelTrainingOptIn ?? this.aiModelTrainingOptIn,
    );
  }

  factory SettingsModel.fromMap(Map<String, dynamic> map) {
    return SettingsModel(
      darkMode: map['darkMode'] as bool? ?? true,
      preferredLanguage: MusicLanguage.fromCode(
        map['preferredLanguage'] as String?,
      ),
      privateSession: map['privateSession'] as bool? ?? false,
      pushNotificationsEnabled:
          map['pushNotificationsEnabled'] as bool? ?? true,
      dataSaverMode: map['dataSaverMode'] as bool? ?? false,
      wifiOnlyDownloads: map['wifiOnlyDownloads'] as bool? ?? true,
      aiCopilotEnabled: map['aiCopilotEnabled'] as bool? ?? true,
      personalizationEnabled: map['personalizationEnabled'] as bool? ?? true,
      saveListeningHistory: map['saveListeningHistory'] as bool? ?? true,
      analyticsEnabled: map['analyticsEnabled'] as bool? ?? true,
      aiModelTrainingOptIn: map['aiModelTrainingOptIn'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'darkMode': darkMode,
      'preferredLanguage': preferredLanguage.code,
      'privateSession': privateSession,
      'pushNotificationsEnabled': pushNotificationsEnabled,
      'dataSaverMode': dataSaverMode,
      'wifiOnlyDownloads': wifiOnlyDownloads,
      'aiCopilotEnabled': aiCopilotEnabled,
      'personalizationEnabled': personalizationEnabled,
      'saveListeningHistory': saveListeningHistory,
      'analyticsEnabled': analyticsEnabled,
      'aiModelTrainingOptIn': aiModelTrainingOptIn,
    };
  }

  /// Payload accepted by `PATCH /api/v1/users/me/preferences`.
  Map<String, dynamic> toBackendPreferencesPayload() {
    return toMap();
  }
}
