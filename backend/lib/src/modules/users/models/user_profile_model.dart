/// Aggregated personal statistics computed strictly from the authenticated
/// user's MongoDB records (SRS §10, §11.2, BR-001, BR-002).
class ProfileStatsModel {
  const ProfileStatsModel({
    this.playlistsCount = 0,
    this.likedTracksCount = 0,
    this.followedArtistsCount = 0,
    this.savedAlbumsCount = 0,
    this.aiTasksCount = 0,
    this.totalPlaysCount = 0,
    this.totalMinutesListened = 0,
  });

  final int playlistsCount;
  final int likedTracksCount;
  final int followedArtistsCount;
  final int savedAlbumsCount;
  final int aiTasksCount;
  final int totalPlaysCount;
  final int totalMinutesListened;

  Map<String, Object?> toJson() => <String, Object?>{
    'playlistsCount': playlistsCount,
    'likedTracksCount': likedTracksCount,
    'followedArtistsCount': followedArtistsCount,
    'savedAlbumsCount': savedAlbumsCount,
    'aiTasksCount': aiTasksCount,
    'totalPlaysCount': totalPlaysCount,
    'totalMinutesListened': totalMinutesListened,
  };
}

/// Compact summary of a playlist owned by the authenticated user.
class ProfilePlaylistPreview {
  const ProfilePlaylistPreview({
    required this.id,
    required this.title,
    this.description,
    this.coverUrl,
    this.trackCount = 0,
    this.visibility = 'private',
    this.isAiGenerated = false,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String? description;
  final String? coverUrl;
  final int trackCount;
  final String visibility;
  final bool isAiGenerated;
  final DateTime? updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'description': description,
    'coverUrl': coverUrl,
    'trackCount': trackCount,
    'visibility': visibility,
    'isAiGenerated': isAiGenerated,
    'updatedAt': updatedAt?.toUtc().toIso8601String(),
  };
}

/// Real personal activity entry derived from the user's MongoDB records
/// (`playlists`, `ai_tasks`, or `listening_history`).
class ProfileActivityItem {
  const ProfileActivityItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.subtitle,
    this.timestamp,
  });

  final String id;
  final String kind;
  final String title;
  final String subtitle;
  final DateTime? timestamp;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind,
    'title': title,
    'subtitle': subtitle,
    'timestamp': timestamp?.toUtc().toIso8601String(),
  };
}

/// Authenticated user's full profile view returned by `GET /api/v1/users/me`
/// and `PATCH /api/v1/users/me` (SRS FR-AUTH-05, §10, §11.2).
///
/// Strictly omits `passwordHash`, session tokens, and any private security
/// credentials.
class UserProfileModel {
  const UserProfileModel({
    required this.userId,
    required this.email,
    required this.displayName,
    required this.handle,
    this.bio,
    this.avatarUrl,
    this.role = 'listener',
    this.accountStatus = 'active',
    this.isEmailVerified = false,
    this.onboardingCompleted = false,
    this.planLabel = 'Free Listener',
    this.favoriteGenres = const <String>[],
    this.stats = const ProfileStatsModel(),
    this.playlists = const <ProfilePlaylistPreview>[],
    this.recentActivity = const <ProfileActivityItem>[],
    this.createdAt,
    this.updatedAt,
  });

  final String userId;
  final String email;
  final String displayName;
  final String handle;
  final String? bio;
  final String? avatarUrl;
  final String role;
  final String accountStatus;
  final bool isEmailVerified;
  final bool onboardingCompleted;
  final String planLabel;
  final List<String> favoriteGenres;
  final ProfileStatsModel stats;
  final List<ProfilePlaylistPreview> playlists;
  final List<ProfileActivityItem> recentActivity;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'userId': userId,
    'email': email,
    'displayName': displayName,
    'handle': handle,
    'bio': bio,
    'avatarUrl': avatarUrl,
    'role': role,
    'accountStatus': accountStatus,
    'isEmailVerified': isEmailVerified,
    'onboardingCompleted': onboardingCompleted,
    'planLabel': planLabel,
    'favoriteGenres': favoriteGenres,
    'stats': stats.toJson(),
    'playlists': playlists.map((p) => p.toJson()).toList(growable: false),
    'recentActivity': recentActivity
        .map((a) => a.toJson())
        .toList(growable: false),
    'createdAt': createdAt?.toUtc().toIso8601String(),
    'updatedAt': updatedAt?.toUtc().toIso8601String(),
  };
}
