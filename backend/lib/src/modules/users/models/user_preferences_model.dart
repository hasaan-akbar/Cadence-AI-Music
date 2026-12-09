/// User onboarding and listening preferences stored inside the MongoDB `users`
/// document (`preferences` subdocument + `onboardingCompleted` flag).
class UserPreferencesModel {
  const UserPreferencesModel({
    required this.userId,
    this.favoriteGenres = const <String>[],
    this.preferredLanguage = 'en',
    this.darkMode = true,
    this.onboardingCompleted = false,
    this.updatedAt,
  });

  final String userId;
  final List<String> favoriteGenres;
  final String preferredLanguage;
  final bool darkMode;
  final bool onboardingCompleted;
  final DateTime? updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'userId': userId,
    'favoriteGenres': favoriteGenres,
    'preferredLanguage': preferredLanguage,
    'darkMode': darkMode,
    'onboardingCompleted': onboardingCompleted,
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
  };
}
