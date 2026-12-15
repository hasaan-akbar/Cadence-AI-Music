/// Aggregated account statistics returned by `GET /api/v1/users/me`.
class ProfileStats {
  const ProfileStats({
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

  factory ProfileStats.fromMap(Map<String, dynamic> map) {
    return ProfileStats(
      playlistsCount: _readInt(map['playlistsCount']),
      likedTracksCount: _readInt(map['likedTracksCount']),
      followedArtistsCount: _readInt(map['followedArtistsCount']),
      savedAlbumsCount: _readInt(map['savedAlbumsCount']),
      aiTasksCount: _readInt(map['aiTasksCount']),
      totalPlaysCount: _readInt(map['totalPlaysCount']),
      totalMinutesListened: _readInt(map['totalMinutesListened']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'playlistsCount': playlistsCount,
    'likedTracksCount': likedTracksCount,
    'followedArtistsCount': followedArtistsCount,
    'savedAlbumsCount': savedAlbumsCount,
    'aiTasksCount': aiTasksCount,
    'totalPlaysCount': totalPlaysCount,
    'totalMinutesListened': totalMinutesListened,
  };

  static int _readInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    if (raw is String) return int.tryParse(raw) ?? 0;
    return 0;
  }
}

/// Compact playlist preview owned by the authenticated user.
class ProfilePlaylistItem {
  const ProfilePlaylistItem({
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

  factory ProfilePlaylistItem.fromMap(Map<String, dynamic> map) {
    return ProfilePlaylistItem(
      id: (map['id'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Untitled Playlist',
      description: map['description'] as String?,
      coverUrl: map['coverUrl'] as String?,
      trackCount: ProfileStats._readInt(map['trackCount']),
      visibility: (map['visibility'] as String?) ?? 'private',
      isAiGenerated: (map['isAiGenerated'] as bool?) ?? false,
      updatedAt: _parseDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'title': title,
    'description': description,
    'coverUrl': coverUrl,
    'trackCount': trackCount,
    'visibility': visibility,
    'isAiGenerated': isAiGenerated,
    'updatedAt': updatedAt?.toUtc().toIso8601String(),
  };

  static DateTime? _parseDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }
}

/// Real personal activity item derived from MongoDB (`ai_tasks`, `playlists`,
/// or `listening_history`).
class ProfileActivityEntry {
  const ProfileActivityEntry({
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

  factory ProfileActivityEntry.fromMap(Map<String, dynamic> map) {
    return ProfileActivityEntry(
      id: (map['id'] as String?) ?? '',
      kind: (map['kind'] as String?) ?? 'listening',
      title: (map['title'] as String?) ?? '',
      subtitle: (map['subtitle'] as String?) ?? '',
      timestamp: ProfilePlaylistItem._parseDate(map['timestamp']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'id': id,
    'kind': kind,
    'title': title,
    'subtitle': subtitle,
    'timestamp': timestamp?.toUtc().toIso8601String(),
  };
}

/// Represents the authenticated user's profile, real account statistics, and
/// recent activity returned by the Dart backend (`GET /api/v1/users/me`).
class ProfileModel {
  const ProfileModel({
    required this.userId,
    required this.displayName,
    this.email = '',
    this.handle = '',
    this.bio,
    this.avatarUrl,
    this.role = 'listener',
    this.accountStatus = 'active',
    this.isEmailVerified = false,
    this.onboardingCompleted = false,
    this.planLabel = 'Free Listener',
    this.favoriteGenres = const <String>[],
    this.stats = const ProfileStats(),
    this.playlists = const <ProfilePlaylistItem>[],
    this.recentActivity = const <ProfileActivityEntry>[],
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
  final ProfileStats stats;
  final List<ProfilePlaylistItem> playlists;
  final List<ProfileActivityEntry> recentActivity;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Normalized handle prefixed with `@` for display and sharing.
  String get formattedHandle {
    final clean = handle.trim();
    if (clean.isEmpty) return '';
    return clean.startsWith('@') ? clean : '@$clean';
  }

  /// Up to two uppercase initials for avatar fallback when no avatar image is set.
  String get initials {
    final parts = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) {
      if (email.trim().isNotEmpty) {
        return email.trim().substring(0, 1).toUpperCase();
      }
      return 'C';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  ProfileModel copyWith({
    String? displayName,
    String? handle,
    String? bio,
    bool clearBio = false,
    String? avatarUrl,
    bool clearAvatarUrl = false,
    List<String>? favoriteGenres,
    ProfileStats? stats,
    List<ProfilePlaylistItem>? playlists,
    List<ProfileActivityEntry>? recentActivity,
  }) {
    return ProfileModel(
      userId: userId,
      email: email,
      displayName: displayName ?? this.displayName,
      handle: handle ?? this.handle,
      bio: clearBio ? null : (bio ?? this.bio),
      avatarUrl: clearAvatarUrl ? null : (avatarUrl ?? this.avatarUrl),
      role: role,
      accountStatus: accountStatus,
      isEmailVerified: isEmailVerified,
      onboardingCompleted: onboardingCompleted,
      planLabel: planLabel,
      favoriteGenres: favoriteGenres ?? this.favoriteGenres,
      stats: stats ?? this.stats,
      playlists: playlists ?? this.playlists,
      recentActivity: recentActivity ?? this.recentActivity,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  factory ProfileModel.fromMap(Map<String, dynamic> map) {
    final rawStats = map['stats'];
    final stats = rawStats is Map
        ? ProfileStats.fromMap(Map<String, dynamic>.from(rawStats))
        : const ProfileStats();

    final rawPlaylists = map['playlists'];
    final playlists = rawPlaylists is List
        ? rawPlaylists
              .whereType<Map>()
              .map(
                (item) => ProfilePlaylistItem.fromMap(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <ProfilePlaylistItem>[];

    final rawActivity = map['recentActivity'];
    final recentActivity = rawActivity is List
        ? rawActivity
              .whereType<Map>()
              .map(
                (item) => ProfileActivityEntry.fromMap(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <ProfileActivityEntry>[];

    return ProfileModel(
      userId: (map['userId'] as String?) ?? (map['id'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? '',
      handle: (map['handle'] as String?) ?? '',
      bio: map['bio'] as String?,
      avatarUrl: map['avatarUrl'] as String?,
      role: (map['role'] as String?) ?? 'listener',
      accountStatus: (map['accountStatus'] as String?) ?? 'active',
      isEmailVerified: (map['isEmailVerified'] as bool?) ?? false,
      onboardingCompleted: (map['onboardingCompleted'] as bool?) ?? false,
      planLabel: (map['planLabel'] as String?) ?? 'Free Listener',
      favoriteGenres: List<String>.from(
        map['favoriteGenres'] as Iterable? ?? const <String>[],
      ),
      stats: stats,
      playlists: playlists,
      recentActivity: recentActivity,
      createdAt: ProfilePlaylistItem._parseDate(map['createdAt']),
      updatedAt: ProfilePlaylistItem._parseDate(map['updatedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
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
      'stats': stats.toMap(),
      'playlists': playlists.map((p) => p.toMap()).toList(growable: false),
      'recentActivity': recentActivity
          .map((a) => a.toMap())
          .toList(growable: false),
      'createdAt': createdAt?.toUtc().toIso8601String(),
      'updatedAt': updatedAt?.toUtc().toIso8601String(),
    };
  }
}
