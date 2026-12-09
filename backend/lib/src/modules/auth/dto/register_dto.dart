import '../../../shared/exceptions/api_exception.dart';

/// Validated request payload for `POST /api/v1/auth/register`.
class RegisterDto {
  const RegisterDto({
    required this.displayName,
    required this.email,
    required this.password,
    required this.favoriteGenres,
    required this.acceptedTerms,
  });

  static final RegExp _emailPattern = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  static const int minDisplayNameLength = 2;
  static const int maxDisplayNameLength = 80;
  static const int minPasswordLength = 8;
  static const int maxPasswordLength = 128;
  static const int maxFavoriteGenres = 20;
  static const int maxGenreLength = 40;

  final String displayName;
  final String email;
  final String password;
  final List<String> favoriteGenres;
  final bool acceptedTerms;

  factory RegisterDto.fromJson(Map<String, Object?> json) {
    final rawName = json['displayName'];
    if (rawName is! String || rawName.trim().isEmpty) {
      throw const BadRequestException(
        'Display name is required.',
        code: 'invalid_display_name',
      );
    }
    final displayName = rawName.trim();
    if (displayName.length < minDisplayNameLength ||
        displayName.length > maxDisplayNameLength) {
      throw const BadRequestException(
        'Display name must be between 2 and 80 characters.',
        code: 'invalid_display_name',
      );
    }

    final rawEmail = json['email'];
    if (rawEmail is! String || rawEmail.trim().isEmpty) {
      throw const BadRequestException(
        'Email address is required.',
        code: 'invalid_email',
      );
    }
    final email = rawEmail.trim().toLowerCase();
    if (email.length > 254 || !_emailPattern.hasMatch(email)) {
      throw const BadRequestException(
        'Enter a valid email address.',
        code: 'invalid_email',
      );
    }

    final rawPassword = json['password'];
    if (rawPassword is! String || rawPassword.isEmpty) {
      throw const BadRequestException(
        'Password is required.',
        code: 'invalid_password',
      );
    }
    if (rawPassword.length < minPasswordLength) {
      throw const BadRequestException(
        'Password must be at least 8 characters.',
        code: 'weak_password',
      );
    }
    if (rawPassword.length > maxPasswordLength) {
      throw const BadRequestException(
        'Password must be at most 128 characters.',
        code: 'invalid_password',
      );
    }

    final rawTerms = json['acceptedTerms'];
    if (rawTerms != true) {
      throw const BadRequestException(
        'Please accept the Terms of Service and Privacy Policy.',
        code: 'terms_not_accepted',
      );
    }

    final favoriteGenres = _parseGenres(json['favoriteGenres']);

    return RegisterDto(
      displayName: displayName,
      email: email,
      password: rawPassword,
      favoriteGenres: favoriteGenres,
      acceptedTerms: true,
    );
  }

  static List<String> _parseGenres(Object? raw) {
    if (raw == null) return const <String>[];
    if (raw is! List) {
      throw const BadRequestException(
        'favoriteGenres must be a list of strings.',
        code: 'invalid_favorite_genres',
      );
    }

    final seen = <String>{};
    final result = <String>[];
    for (final entry in raw) {
      if (entry is! String) {
        throw const BadRequestException(
          'Each favorite genre must be a string.',
          code: 'invalid_favorite_genres',
        );
      }
      final trimmed = entry.trim();
      if (trimmed.isEmpty) continue;
      if (trimmed.length > maxGenreLength) {
        throw const BadRequestException(
          'Each favorite genre must be at most 40 characters.',
          code: 'invalid_favorite_genres',
        );
      }
      if (seen.add(trimmed.toLowerCase())) {
        result.add(trimmed);
      }
      if (result.length > maxFavoriteGenres) {
        throw const BadRequestException(
          'You may select at most 20 favorite genres.',
          code: 'invalid_favorite_genres',
        );
      }
    }
    return List<String>.unmodifiable(result);
  }
}
