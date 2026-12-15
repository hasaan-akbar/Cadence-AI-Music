import '../../music_player/models/track_model.dart';

/// Authenticated participant inside a private Sonic Sync listening session.
class SyncSessionMemberModel {
  const SyncSessionMemberModel({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    this.isHost = false,
  });

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final bool isHost;

  factory SyncSessionMemberModel.fromMap(Map<String, dynamic> map) {
    return SyncSessionMemberModel(
      userId: (map['userId'] as String?) ?? '',
      displayName: (map['displayName'] as String?) ?? 'Listener',
      avatarUrl: map['avatarUrl'] as String?,
      isHost: (map['isHost'] as bool?) ?? false,
    );
  }
}

/// Synchronized catalog track snapshot attached to a private sync session.
class SyncTrackModel {
  const SyncTrackModel({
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

  TrackModel toTrackModel() => TrackModel(
    id: trackId,
    title: title,
    artistId: artistId,
    artistName: artistName,
    audioUrl: audioUrl,
    durationSeconds: durationSeconds,
    artworkUrl: artworkUrl,
  );

  factory SyncTrackModel.fromMap(Map<String, dynamic> map) {
    return SyncTrackModel(
      trackId: (map['trackId'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Untitled Track',
      artistId: (map['artistId'] as String?) ?? '',
      artistName: (map['artistName'] as String?) ?? 'Unknown Artist',
      audioUrl: (map['audioUrl'] as String?) ?? '',
      durationSeconds: (map['durationSeconds'] as num?)?.round() ?? 0,
      artworkUrl: map['artworkUrl'] as String?,
    );
  }
}

/// Private-by-default listening sync session returned by `/api/v1/social-sync/*`.
class SyncSessionModel {
  const SyncSessionModel({
    required this.sessionId,
    required this.inviteCode,
    required this.title,
    required this.hostUserId,
    required this.hostDisplayName,
    required this.isHost,
    this.isPrivate = true,
    this.status = 'active',
    this.memberCount = 1,
    this.members = const <SyncSessionMemberModel>[],
    this.currentTrack,
    this.playlistId,
    this.positionSeconds = 0,
    this.isPlaying = false,
  });

  final String sessionId;
  final String inviteCode;
  final String title;
  final String hostUserId;
  final String hostDisplayName;
  final bool isHost;
  final bool isPrivate;
  final String status;
  final int memberCount;
  final List<SyncSessionMemberModel> members;
  final SyncTrackModel? currentTrack;
  final String? playlistId;
  final int positionSeconds;
  final bool isPlaying;

  factory SyncSessionModel.fromMap(Map<String, dynamic> map) {
    final rawMembers = map['members'];
    final members = rawMembers is List
        ? rawMembers
              .whereType<Map>()
              .map(
                (m) => SyncSessionMemberModel.fromMap(
                  Map<String, dynamic>.from(m),
                ),
              )
              .toList(growable: false)
        : const <SyncSessionMemberModel>[];
    final rawTrack = map['currentTrack'];
    final track = rawTrack is Map
        ? SyncTrackModel.fromMap(Map<String, dynamic>.from(rawTrack))
        : null;

    return SyncSessionModel(
      sessionId: (map['sessionId'] as String?) ?? '',
      inviteCode: (map['inviteCode'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Listening Sync Session',
      hostUserId: (map['hostUserId'] as String?) ?? '',
      hostDisplayName: (map['hostDisplayName'] as String?) ?? 'Session Host',
      isHost: (map['isHost'] as bool?) ?? false,
      isPrivate: (map['isPrivate'] as bool?) ?? true,
      status: (map['status'] as String?) ?? 'active',
      memberCount: (map['memberCount'] as num?)?.round() ?? members.length,
      members: members,
      currentTrack: track,
      playlistId: map['playlistId'] as String?,
      positionSeconds: (map['positionSeconds'] as num?)?.round() ?? 0,
      isPlaying: (map['isPlaying'] as bool?) ?? false,
    );
  }
}

/// Real personal Sonic Summary computed from MongoDB listening history.
class PersonalSonicSummaryModel {
  const PersonalSonicSummaryModel({
    this.totalPlays = 0,
    this.topGenre,
    this.averageBpm,
    this.uniqueTrackCount = 0,
  });

  final int totalPlays;
  final String? topGenre;
  final int? averageBpm;
  final int uniqueTrackCount;

  factory PersonalSonicSummaryModel.fromMap(Map<String, dynamic> map) {
    return PersonalSonicSummaryModel(
      totalPlays: (map['totalPlays'] as num?)?.round() ?? 0,
      topGenre: map['topGenre'] as String?,
      averageBpm: (map['averageBpm'] as num?)?.round(),
      uniqueTrackCount: (map['uniqueTrackCount'] as num?)?.round() ?? 0,
    );
  }
}

/// Owned playlist available to launch as a private sync session deck.
class SyncablePlaylistModel {
  const SyncablePlaylistModel({
    required this.playlistId,
    required this.name,
    required this.trackCount,
    this.visibility = 'private',
  });

  final String playlistId;
  final String name;
  final int trackCount;
  final String visibility;

  factory SyncablePlaylistModel.fromMap(Map<String, dynamic> map) {
    return SyncablePlaylistModel(
      playlistId: (map['playlistId'] as String?) ?? '',
      name: (map['name'] as String?) ?? 'Untitled Playlist',
      trackCount: (map['trackCount'] as num?)?.round() ?? 0,
      visibility: (map['visibility'] as String?) ?? 'private',
    );
  }
}

/// Overview payload returned by `GET /api/v1/social-sync/overview`.
class SocialSyncOverviewModel {
  const SocialSyncOverviewModel({
    this.activeSessions = const <SyncSessionModel>[],
    this.sonicSummary = const PersonalSonicSummaryModel(),
    this.playlists = const <SyncablePlaylistModel>[],
  });

  final List<SyncSessionModel> activeSessions;
  final PersonalSonicSummaryModel sonicSummary;
  final List<SyncablePlaylistModel> playlists;
}
