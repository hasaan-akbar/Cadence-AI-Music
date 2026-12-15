import '../../../shared/exceptions/api_exception.dart';

/// Validated payload for `PATCH /api/v1/users/me` (SRS FR-AUTH-05, §11.2).
///
/// Only permits user-editable profile attributes (`displayName`, `bio`,
/// `avatarUrl`, `avatarMediaId`, `handle`, `favoriteGenres`). Any attempt to
/// modify privileged or immutable fields (`role`, `accountStatus`,
/// `passwordHash`, `email`, `userId`, etc.) is explicitly rejected with
/// `400 Bad Request`.
class UpdateProfileDto {
  const UpdateProfileDto({
    this.displayName,
    this.hasBio = false,
    this.bio,
    this.hasAvatarUrl = false,
    this.avatarUrl,
    this.hasAvatarMediaId = false,
    this.avatarMediaId,
    this.handle,
    this.favoriteGenres,
  });

  static const Set<String> _allowedKeys = <String>{
    'displayName',
    'bio',
    'avatarUrl',
    'avatarMediaId',
    'handle',
    'favoriteGenres',
  };

  static final RegExp _handlePattern = RegExp(r'^[a-z0-9._-]{3,30}$');
  static final RegExp _mediaIdPattern = RegExp(r'^[a-zA-Z0-9_-]{3,80}$');

  final String? displayName;
  final bool hasBio;
  final String? bio;
  final bool hasAvatarUrl;
  final String? avatarUrl;
  final bool hasAvatarMediaId;
  final String? avatarMediaId;
  final String? handle;
  final List<String>? favoriteGenres;

  bool get isEmpty =>
      displayName == null &&
      !hasBio &&
      !hasAvatarUrl &&
      !hasAvatarMediaId &&
      handle == null &&
      favoriteGenres == null;

  UpdateProfileDto copyWithResolvedAvatar({
    required String? avatarUrl,
    required String? avatarMediaId,
  }) {
    return UpdateProfileDto(
      displayName: displayName,
      hasBio: hasBio,
      bio: bio,
      hasAvatarUrl: true,
      avatarUrl: avatarUrl,
      hasAvatarMediaId: true,
      avatarMediaId: avatarMediaId,
      handle: handle,
      favoriteGenres: favoriteGenres,
    );
  }

  factory UpdateProfileDto.fromJson(Map<String, Object?> json) {
    final unknownKeys = json.keys
        .where((key) => !_allowedKeys.contains(key))
        .toList(growable: false);
    if (unknownKeys.isNotEmpty) {
      throw BadRequestException(
        'Unsupported profile fields: ${unknownKeys.join(', ')}.',
        code: 'unsupported_profile_fields',
      );
    }

    String? displayName;
    if (json.containsKey('displayName')) {
      final raw = json['displayName'];
      if (raw is! String) {
        throw const BadRequestException('displayName must be a string.');
      }
      final trimmed = raw.trim();
      if (trimmed.length < 2 || trimmed.length > 80) {
        throw const BadRequestException(
          'displayName must be between 2 and 80 characters.',
        );
      }
      displayName = trimmed;
    }

    var hasBio = false;
    String? bio;
    if (json.containsKey('bio')) {
      hasBio = true;
      final raw = json['bio'];
      if (raw == null) {
        bio = null;
      } else if (raw is String) {
        final trimmed = raw.trim();
        if (trimmed.length > 200) {
          throw const BadRequestException(
            'bio must be 200 characters or fewer.',
          );
        }
        bio = trimmed.isEmpty ? null : trimmed;
      } else {
        throw const BadRequestException('bio must be a string or null.');
      }
    }

    var hasAvatarUrl = false;
    String? avatarUrl;
    if (json.containsKey('avatarUrl')) {
      hasAvatarUrl = true;
      final raw = json['avatarUrl'];
      if (raw == null) {
        avatarUrl = null;
      } else if (raw is String) {
        final trimmed = raw.trim();
        if (trimmed.isEmpty) {
          avatarUrl = null;
        } else {
          if (trimmed.length > 500) {
            throw const BadRequestException(
              'avatarUrl must be 500 characters or fewer.',
            );
          }
          final validScheme =
              trimmed.startsWith('https://') ||
              trimmed.startsWith('http://') ||
              trimmed.startsWith('/api/v1/media/');
          if (!validScheme) {
            throw const BadRequestException(
              'avatarUrl must be an http(s) URL or a /api/v1/media/ path.',
            );
          }
          avatarUrl = trimmed;
        }
      } else {
        throw const BadRequestException('avatarUrl must be a string or null.');
      }
    }

    var hasAvatarMediaId = false;
    String? avatarMediaId;
    if (json.containsKey('avatarMediaId')) {
      hasAvatarMediaId = true;
      final raw = json['avatarMediaId'];
      if (raw == null) {
        avatarMediaId = null;
      } else if (raw is String) {
        final trimmed = raw.trim();
        if (trimmed.isEmpty) {
          avatarMediaId = null;
        } else {
          if (!_mediaIdPattern.hasMatch(trimmed)) {
            throw const BadRequestException(
              'avatarMediaId must be a valid media identifier.',
            );
          }
          avatarMediaId = trimmed;
        }
      } else {
        throw const BadRequestException(
          'avatarMediaId must be a string or null.',
        );
      }
    }

    String? handle;
    if (json.containsKey('handle')) {
      final raw = json['handle'];
      if (raw is! String) {
        throw const BadRequestException('handle must be a string.');
      }
      var normalized = raw.trim().toLowerCase();
      if (normalized.startsWith('@')) {
        normalized = normalized.substring(1);
      }
      if (!_handlePattern.hasMatch(normalized)) {
        throw const BadRequestException(
          'handle must be 3 to 30 characters using lowercase letters, numbers, '
          'periods, underscores, or hyphens.',
        );
      }
      handle = normalized;
    }

    List<String>? favoriteGenres;
    if (json.containsKey('favoriteGenres')) {
      final raw = json['favoriteGenres'];
      if (raw is! List) {
        throw const BadRequestException(
          'favoriteGenres must be a list of strings.',
        );
      }
      if (raw.length > 10) {
        throw const BadRequestException(
          'You can select at most 10 favorite genres.',
        );
      }
      final seen = <String>{};
      final normalizedGenres = <String>[];
      for (final item in raw) {
        if (item is! String) {
          throw const BadRequestException(
            'Each favorite genre must be a string.',
          );
        }
        final trimmed = item.trim();
        if (trimmed.isEmpty || trimmed.length > 40) {
          throw const BadRequestException(
            'Each favorite genre must be between 1 and 40 characters.',
          );
        }
        final key = trimmed.toLowerCase();
        if (seen.add(key)) {
          normalizedGenres.add(trimmed);
        }
      }
      favoriteGenres = normalizedGenres;
    }

    final dto = UpdateProfileDto(
      displayName: displayName,
      hasBio: hasBio,
      bio: bio,
      hasAvatarUrl: hasAvatarUrl,
      avatarUrl: avatarUrl,
      hasAvatarMediaId: hasAvatarMediaId,
      avatarMediaId: avatarMediaId,
      handle: handle,
      favoriteGenres: favoriteGenres,
    );

    if (dto.isEmpty) {
      throw const BadRequestException(
        'Provide at least one profile field to update.',
      );
    }

    return dto;
  }
}
