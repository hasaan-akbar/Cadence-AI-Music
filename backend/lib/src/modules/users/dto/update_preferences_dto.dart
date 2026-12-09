import '../../../shared/exceptions/api_exception.dart';

/// Validated request payload for `PATCH /api/v1/users/me/preferences`.
class UpdatePreferencesDto {
  const UpdatePreferencesDto({
    this.favoriteGenres,
    this.preferredLanguage,
    this.darkMode,
    this.onboardingCompleted,
  });

  static const Set<String> supportedLanguages = <String>{
    'en',
    'ur',
    'hi',
    'ar',
    'es',
    'ko',
    'ja',
    'inst',
  };

  static const int maxGenres = 20;
  static const int maxGenreLength = 40;

  final List<String>? favoriteGenres;
  final String? preferredLanguage;
  final bool? darkMode;
  final bool? onboardingCompleted;

  bool get isEmpty =>
      favoriteGenres == null &&
      preferredLanguage == null &&
      darkMode == null &&
      onboardingCompleted == null;

  factory UpdatePreferencesDto.fromJson(Map<String, Object?> json) {
    List<String>? parsedGenres;
    if (json.containsKey('favoriteGenres')) {
      final raw = json['favoriteGenres'];
      if (raw is! List) {
        throw const BadRequestException(
          'favoriteGenres must be a list of strings.',
          code: 'invalid_favorite_genres',
        );
      }
      final seen = <String>{};
      final sanitized = <String>[];
      for (final item in raw) {
        if (item is! String) {
          throw const BadRequestException(
            'Each item in favoriteGenres must be a string.',
            code: 'invalid_favorite_genres',
          );
        }
        final trimmed = item.trim();
        if (trimmed.isEmpty || trimmed.length > maxGenreLength) {
          throw const BadRequestException(
            'Each genre must be between 1 and 40 characters.',
            code: 'invalid_favorite_genres',
          );
        }
        if (seen.add(trimmed.toLowerCase())) {
          sanitized.add(trimmed);
        }
      }
      if (sanitized.length > maxGenres) {
        throw const BadRequestException(
          'At most 20 favorite genres may be selected.',
          code: 'too_many_genres',
        );
      }
      parsedGenres = sanitized;
    }

    String? parsedLanguage;
    if (json.containsKey('preferredLanguage')) {
      final raw = json['preferredLanguage'];
      if (raw is! String || !supportedLanguages.contains(raw.trim())) {
        throw const BadRequestException(
          'Unsupported preferredLanguage value.',
          code: 'invalid_preferred_language',
        );
      }
      parsedLanguage = raw.trim();
    }

    bool? parsedDarkMode;
    if (json.containsKey('darkMode')) {
      final raw = json['darkMode'];
      if (raw is! bool) {
        throw const BadRequestException(
          'darkMode must be a boolean.',
          code: 'invalid_dark_mode',
        );
      }
      parsedDarkMode = raw;
    }

    bool? parsedOnboarding;
    if (json.containsKey('onboardingCompleted')) {
      final raw = json['onboardingCompleted'];
      if (raw is! bool) {
        throw const BadRequestException(
          'onboardingCompleted must be a boolean.',
          code: 'invalid_onboarding_flag',
        );
      }
      parsedOnboarding = raw;
    }

    final dto = UpdatePreferencesDto(
      favoriteGenres: parsedGenres,
      preferredLanguage: parsedLanguage,
      darkMode: parsedDarkMode,
      onboardingCompleted: parsedOnboarding,
    );
    if (dto.isEmpty) {
      throw const BadRequestException(
        'At least one preference field must be provided.',
        code: 'empty_preferences_update',
      );
    }
    return dto;
  }
}
