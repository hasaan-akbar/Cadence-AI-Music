/// Internal-only security credential record read inside [UserSecurityService].
/// Never serialized to HTTP responses.
class SecurityAccountRecord {
  const SecurityAccountRecord({
    required this.userId,
    required this.email,
    required this.passwordHash,
    required this.accountStatus,
    this.isEmailVerified = false,
    this.passwordUpdatedAt,
    this.createdAt,
  });

  final String userId;
  final String email;
  final String passwordHash;
  final String accountStatus;
  final bool isEmailVerified;
  final DateTime? passwordUpdatedAt;
  final DateTime? createdAt;
}

/// Sanitized active session summary returned to the owning authenticated user.
/// Strictly omits refresh token hashes and raw JWT strings.
class ActiveSessionView {
  const ActiveSessionView({
    required this.sessionId,
    required this.isCurrent,
    required this.createdAt,
    required this.expiresAt,
    this.label = 'Cadence AI Session',
  });

  final String sessionId;
  final bool isCurrent;
  final DateTime createdAt;
  final DateTime expiresAt;
  final String label;

  Map<String, Object?> toJson() => <String, Object?>{
    'sessionId': sessionId,
    'isCurrent': isCurrent,
    'label': label,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'expiresAt': expiresAt.toUtc().toIso8601String(),
  };
}

/// Authenticated user's security posture & active backend sessions
/// (`GET /api/v1/users/me/security`, SRS FR-SEC-01, FR-SEC-02, Screen 39).
class UserSecurityOverviewModel {
  const UserSecurityOverviewModel({
    required this.userId,
    required this.email,
    required this.isEmailVerified,
    required this.accountStatus,
    required this.sessions,
    this.passwordUpdatedAt,
    this.createdAt,
  });

  final String userId;
  final String email;
  final bool isEmailVerified;
  final String accountStatus;
  final List<ActiveSessionView> sessions;
  final DateTime? passwordUpdatedAt;
  final DateTime? createdAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'userId': userId,
    'email': email,
    'isEmailVerified': isEmailVerified,
    'accountStatus': accountStatus,
    'passwordHashAlgorithm': 'Argon2id',
    'activeSessionsCount': sessions.length,
    'passwordUpdatedAt': passwordUpdatedAt?.toUtc().toIso8601String(),
    'createdAt': createdAt?.toUtc().toIso8601String(),
    'sessions': sessions.map((s) => s.toJson()).toList(growable: false),
  };
}

/// Sanitized owner-scoped account data export bundle
/// (`GET /api/v1/users/me/security/export`, SRS FR-SEC-02, §12.2).
///
/// Never includes `passwordHash`, session tokens, or refresh token hashes.
class AccountDataExportModel {
  const AccountDataExportModel({
    required this.exportedAt,
    required this.user,
    required this.preferences,
    required this.summary,
    required this.playlists,
    required this.likedTrackIds,
    required this.savedAlbumIds,
    required this.followedArtistIds,
  });

  final DateTime exportedAt;
  final Map<String, Object?> user;
  final Map<String, Object?> preferences;
  final Map<String, int> summary;
  final List<Map<String, Object?>> playlists;
  final List<String> likedTrackIds;
  final List<String> savedAlbumIds;
  final List<String> followedArtistIds;

  Map<String, Object?> toJson() => <String, Object?>{
    'exportedAt': exportedAt.toUtc().toIso8601String(),
    'user': user,
    'preferences': preferences,
    'summary': summary,
    'playlists': playlists,
    'likedTrackIds': likedTrackIds,
    'savedAlbumIds': savedAlbumIds,
    'followedArtistIds': followedArtistIds,
  };
}
