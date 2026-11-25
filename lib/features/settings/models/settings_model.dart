import '../../../shared/enums/music_language.dart';

/// Application-level user preferences and privacy settings.
class SettingsModel {
  const SettingsModel({
    this.darkMode = true,
    this.preferredLanguage = MusicLanguage.english,
    this.privateSession = false,
    this.pushNotificationsEnabled = true,
  });

  final bool darkMode;
  final MusicLanguage preferredLanguage;
  final bool privateSession;
  final bool pushNotificationsEnabled;

  factory SettingsModel.fromMap(Map<String, dynamic> map) {
    return SettingsModel(
      darkMode: map['darkMode'] as bool? ?? true,
      preferredLanguage: MusicLanguage.fromCode(
        map['preferredLanguage'] as String?,
      ),
      privateSession: map['privateSession'] as bool? ?? false,
      pushNotificationsEnabled:
          map['pushNotificationsEnabled'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'darkMode': darkMode,
      'preferredLanguage': preferredLanguage.code,
      'privateSession': privateSession,
      'pushNotificationsEnabled': pushNotificationsEnabled,
    };
  }
}
