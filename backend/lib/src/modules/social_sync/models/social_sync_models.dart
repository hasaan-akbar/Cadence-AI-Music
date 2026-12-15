/// Authenticated member summary inside a private Sonic Sync session.
/// Strictly omits emails, credentials, and private account metadata.
class SyncSessionMemberRecord {
  const SyncSessionMemberRecord({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    this.isHost = false,
  });

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final bool isHost;

  Map<String, Object?> toApiJson() => <String, Object?>{
    'userId': userId,
    'displayName': displayName,
    'avatarUrl': avatarUrl,
    'isHost': isHost,
  };
}

/// Synchronized catalog track metadata attached to a Sonic Sync session.
class SyncTrackSnapshot {
  const SyncTrackSnapshot({
    required this.trackId,
    required this.title,
    required this.artistId,
    required this.artistName,
    required this.audioUrl,
    required this.durationSeconds,
    this.artworkUrl,
  });

  final String trackId;
  final String title;
  final String artistId;
  final String artistName;
  final String audioUrl;
  final int durationSeconds;
  final String? artworkUrl;

  Map<String, Object?> toApiJson() => <String, Object?>{
    'trackId': trackId,
    'title': title,
    'artistId': artistId,
    'artistName': artistName,
    'audioUrl': audioUrl,
    'durationSeconds': durationSeconds,
    'artworkUrl': artworkUrl,
  };
}

/// Private-by-default listening sync session stored in MongoDB `sync_sessions`
/// (SRS Screen 41, §2.3, §12.4).
class SyncSessionRecord {
  const SyncSessionRecord({
    required this.sessionId,
    required this.inviteCode,
    required this.title,
    required this.hostUserId,
    required this.memberIds,
    this.isPrivate = true,
    this.status = 'active',
    this.currentTrackId,
    this.playlistId,
    this.positionSeconds = 0,
    this.isPlaying = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String sessionId;
  final String inviteCode;
  final String title;
  final String hostUserId;
  final List<String> memberIds;
  final bool isPrivate;

  /// `'active' | 'ended'`
  final String status;
  final String? currentTrackId;
  final String? playlistId;
  final int positionSeconds;
  final bool isPlaying;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool isMember(String userId) => memberIds.contains(userId);
  bool isHost(String userId) => hostUserId == userId;
  bool get isActive => status == 'active';

  SyncSessionRecord copyWith({
    List<String>? memberIds,
    String? status,
    String? currentTrackId,
    bool clearTrackId = false,
    int? positionSeconds,
    bool? isPlaying,
    DateTime? updatedAt,
  }) {
    return SyncSessionRecord(
      sessionId: sessionId,
      inviteCode: inviteCode,
      title: title,
      hostUserId: hostUserId,
      memberIds: memberIds ?? this.memberIds,
      isPrivate: isPrivate,
      status: status ?? this.status,
      currentTrackId: clearTrackId
          ? null
          : (currentTrackId ?? this.currentTrackId),
      playlistId: playlistId,
      positionSeconds: positionSeconds ?? this.positionSeconds,
      isPlaying: isPlaying ?? this.isPlaying,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory SyncSessionRecord.fromDocument(Map<String, dynamic> doc) {
    final rawMembers = doc['memberIds'];
    return SyncSessionRecord(
      sessionId: (doc['sessionId'] as String?) ?? '',
      inviteCode: (doc['inviteCode'] as String?) ?? '',
      title: (doc['title'] as String?) ?? 'Listening Sync Session',
      hostUserId: (doc['hostUserId'] as String?) ?? '',
      memberIds: rawMembers is List
          ? rawMembers.whereType<String>().toList(growable: false)
          : const <String>[],
      isPrivate: (doc['isPrivate'] as bool?) ?? true,
      status: (doc['status'] as String?) ?? 'active',
      currentTrackId: doc['currentTrackId'] as String?,
      playlistId: doc['playlistId'] as String?,
      positionSeconds: (doc['positionSeconds'] as num?)?.round() ?? 0,
      isPlaying: (doc['isPlaying'] as bool?) ?? false,
      createdAt: _parseDate(doc['createdAt']) ?? DateTime.now().toUtc(),
      updatedAt: _parseDate(doc['updatedAt']) ?? DateTime.now().toUtc(),
    );
  }

  Map<String, Object?> toDocument() => <String, Object?>{
    'sessionId': sessionId,
    'inviteCode': inviteCode,
    'title': title,
    'hostUserId': hostUserId,
    'memberIds': memberIds,
    'isPrivate': isPrivate,
    'status': status,
    'currentTrackId': currentTrackId,
    'playlistId': playlistId,
    'positionSeconds': positionSeconds,
    'isPlaying': isPlaying,
    'createdAt': createdAt.toUtc(),
    'updatedAt': updatedAt.toUtc(),
  };

  Map<String, Object?> toApiJson({
    required String callerUserId,
    required List<SyncSessionMemberRecord> members,
    SyncTrackSnapshot? currentTrack,
  }) {
    final hostMember = members.cast<SyncSessionMemberRecord?>().firstWhere(
      (m) => m?.userId == hostUserId,
      orElse: () => null,
    );
    return <String, Object?>{
      'sessionId': sessionId,
      'inviteCode': inviteCode,
      'title': title,
      'hostUserId': hostUserId,
      'hostDisplayName': hostMember?.displayName ?? 'Session Host',
      'isHost': isHost(callerUserId),
      'isPrivate': isPrivate,
      'status': status,
      'memberCount': memberIds.length,
      'members': members.map((m) => m.toApiJson()).toList(growable: false),
      'currentTrack': currentTrack?.toApiJson(),
      'playlistId': playlistId,
      'positionSeconds': positionSeconds,
      'isPlaying': isPlaying,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }
}

/// Real personal Sonic Summary computed from the caller's MongoDB
/// `listening_history` and `tracks` (zero fabricated percentages or telemetry).
class PersonalSonicSummaryRecord {
  const PersonalSonicSummaryRecord({
    required this.totalPlays,
    this.topGenre,
    this.averageBpm,
    this.uniqueTrackCount = 0,
  });

  final int totalPlays;
  final String? topGenre;
  final int? averageBpm;
  final int uniqueTrackCount;

  Map<String, Object?> toApiJson() => <String, Object?>{
    'totalPlays': totalPlays,
    'topGenre': topGenre,
    'averageBpm': averageBpm,
    'uniqueTrackCount': uniqueTrackCount,
  };
}

/// Compact playlist card for linking a user's owned playlist to a sync session.
class SyncablePlaylistRecord {
  const SyncablePlaylistRecord({
    required this.playlistId,
    required this.name,
    required this.trackCount,
    required this.visibility,
  });

  final String playlistId;
  final String name;
  final int trackCount;
  final String visibility;

  Map<String, Object?> toApiJson() => <String, Object?>{
    'playlistId': playlistId,
    'name': name,
    'trackCount': trackCount,
    'visibility': visibility,
  };
}
