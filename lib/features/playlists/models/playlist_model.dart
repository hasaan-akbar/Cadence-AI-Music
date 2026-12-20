import '../../../shared/enums/audio_source_type.dart';
import '../../../shared/enums/music_language.dart';
import '../../music_player/models/track_model.dart';

/// Category filter tabs supported by the Cadence AI Playlists Hub.
enum PlaylistsFilter {
  all('all', 'All'),
  owned('owned', 'By You'),
  ai('ai', 'AI Curated'),
  curated('curated', 'Curated');

  const PlaylistsFilter(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PlaylistsFilter fromApi(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'owned':
      case 'by_you':
        return PlaylistsFilter.owned;
      case 'ai':
      case 'ai_generated':
      case 'ai_curated':
        return PlaylistsFilter.ai;
      case 'curated':
      case 'public':
        return PlaylistsFilter.curated;
      default:
        return PlaylistsFilter.all;
    }
  }
}

/// Sort orders supported by the Cadence AI Playlists Hub.
enum PlaylistsSort {
  recent('recent', 'Recently Updated'),
  alphabetical('alphabetical', 'Title (A–Z)'),
  mostTracks('most_tracks', 'Most Tracks');

  const PlaylistsSort(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PlaylistsSort fromApi(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'alphabetical':
      case 'title':
        return PlaylistsSort.alphabetical;
      case 'most_tracks':
      case 'tracks':
        return PlaylistsSort.mostTracks;
      default:
        return PlaylistsSort.recent;
    }
  }
}

/// Represents a user-created, AI-generated, or curated music playlist.
class PlaylistModel {
  const PlaylistModel({
    required this.id,
    required this.title,
    required this.ownerId,
    this.description,
    this.coverUrl,
    this.artworkMediaId,
    this.trackIds = const <String>[],
    this.trackCount,
    this.totalDurationSeconds = 0,
    this.isPublic = true,
    this.visibility,
    this.isAiGenerated = false,
    this.isOwned = false,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String ownerId;
  final String? description;
  final String? coverUrl;
  final String? artworkMediaId;
  final List<String> trackIds;
  final int? trackCount;
  final int totalDurationSeconds;
  final bool isPublic;
  final String? visibility;
  final bool isAiGenerated;
  final bool isOwned;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  int get resolvedTrackCount => trackCount ?? trackIds.length;

  String get resolvedVisibility =>
      visibility ?? (isPublic ? 'public' : 'private');

  bool get isPrivate => resolvedVisibility == 'private';

  /// Honest origin badge label derived from canonical ownership & AI metadata.
  String get originLabel {
    if (isOwned && isAiGenerated) return 'Your AI Mix';
    if (isOwned) return 'By You';
    if (isAiGenerated) return 'AI Curated';
    return 'Curated';
  }

  /// Human-readable aggregate duration string (e.g., `1h 18m` or `34 min`),
  /// or `null` when duration is 0.
  String? get formattedDuration {
    if (totalDurationSeconds <= 0) return null;
    final totalMinutes = (totalDurationSeconds / 60).round();
    if (totalMinutes < 1) return '< 1 min';
    if (totalMinutes < 60) return '$totalMinutes min';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    return mins == 0 ? '${hours}h' : '${hours}h ${mins}m';
  }

  String get trackCountLabel =>
      resolvedTrackCount == 1 ? '1 Track' : '$resolvedTrackCount Tracks';

  factory PlaylistModel.fromMap(Map<String, dynamic> map) {
    final rawTrackIds = List<String>.from(
      map['trackIds'] as Iterable? ?? const <String>[],
    );
    final rawVisibility = (map['visibility'] as String?)?.trim().toLowerCase();
    final isPublic = rawVisibility != null
        ? rawVisibility == 'public'
        : (map['isPublic'] as bool? ?? true);

    return PlaylistModel(
      id: (map['id'] as String?) ?? (map['playlistId'] as String?) ?? '',
      title: (map['title'] as String?) ?? (map['name'] as String?) ?? '',
      ownerId: map['ownerId'] as String? ?? '',
      description: map['description'] as String?,
      coverUrl:
          (map['artworkUrl'] as String?) ??
          (map['coverUrl'] as String?) ??
          (map['artworkRef'] as String?),
      artworkMediaId: map['artworkMediaId'] as String?,
      trackIds: rawTrackIds,
      trackCount: (map['trackCount'] as num?)?.toInt() ?? rawTrackIds.length,
      totalDurationSeconds: (map['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      isPublic: isPublic,
      visibility: rawVisibility ?? (isPublic ? 'public' : 'private'),
      isAiGenerated: map['isAiGenerated'] as bool? ?? false,
      isOwned: map['isOwned'] as bool? ?? false,
      createdAt: _parseDate(map['createdAt']),
      updatedAt: _parseDate(map['updatedAt'] ?? map['savedAt']),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'ownerId': ownerId,
      'description': description,
      'coverUrl': coverUrl,
      'artworkUrl': coverUrl,
      if (artworkMediaId != null) 'artworkMediaId': artworkMediaId,
      'trackIds': trackIds,
      'trackCount': resolvedTrackCount,
      'totalDurationSeconds': totalDurationSeconds,
      'isPublic': isPublic,
      'visibility': resolvedVisibility,
      'isAiGenerated': isAiGenerated,
      'isOwned': isOwned,
      if (createdAt != null) 'createdAt': createdAt!.toUtc().toIso8601String(),
      if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
    };
  }
}

/// Real category counts returned by `GET /api/v1/playlists`.
class PlaylistsHubCounts {
  const PlaylistsHubCounts({
    this.all = 0,
    this.owned = 0,
    this.ai = 0,
    this.curated = 0,
  });

  final int all;
  final int owned;
  final int ai;
  final int curated;

  int countFor(PlaylistsFilter filter) {
    switch (filter) {
      case PlaylistsFilter.all:
        return all;
      case PlaylistsFilter.owned:
        return owned;
      case PlaylistsFilter.ai:
        return ai;
      case PlaylistsFilter.curated:
        return curated;
    }
  }

  factory PlaylistsHubCounts.fromMap(Map<String, dynamic> map) {
    return PlaylistsHubCounts(
      all: (map['all'] as num?)?.toInt() ?? 0,
      owned: (map['owned'] as num?)?.toInt() ?? 0,
      ai: (map['ai'] as num?)?.toInt() ?? 0,
      curated: (map['curated'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Complete response payload for the Cadence AI Playlists Hub screen.
class PlaylistsHubPayload {
  const PlaylistsHubPayload({
    required this.isAuthenticated,
    required this.activeFilter,
    required this.activeSort,
    required this.query,
    required this.counts,
    required this.playlists,
    this.featured,
  });

  final bool isAuthenticated;
  final PlaylistsFilter activeFilter;
  final PlaylistsSort activeSort;
  final String query;
  final PlaylistsHubCounts counts;
  final PlaylistModel? featured;
  final List<PlaylistModel> playlists;

  factory PlaylistsHubPayload.fromMap(Map<String, dynamic> map) {
    final rawCounts = map['counts'];
    final rawFeatured = map['featured'];
    final rawPlaylists = map['playlists'];

    return PlaylistsHubPayload(
      isAuthenticated: map['isAuthenticated'] as bool? ?? false,
      activeFilter: PlaylistsFilter.fromApi(map['activeFilter'] as String?),
      activeSort: PlaylistsSort.fromApi(map['activeSort'] as String?),
      query: map['query'] as String? ?? '',
      counts: rawCounts is Map<String, dynamic>
          ? PlaylistsHubCounts.fromMap(rawCounts)
          : const PlaylistsHubCounts(),
      featured: rawFeatured is Map<String, dynamic>
          ? PlaylistModel.fromMap(rawFeatured)
          : null,
      playlists: rawPlaylists is List
          ? rawPlaylists
                .whereType<Map<String, dynamic>>()
                .map(PlaylistModel.fromMap)
                .toList(growable: false)
          : const <PlaylistModel>[],
    );
  }
}

/// Uploaded playlist cover media descriptor returned by `POST /api/v1/media/upload`.
class PlaylistCoverUploadResult {
  const PlaylistCoverUploadResult({
    required this.mediaId,
    required this.url,
    required this.mimeType,
    required this.sizeBytes,
  });

  final String mediaId;
  final String url;
  final String mimeType;
  final int sizeBytes;

  factory PlaylistCoverUploadResult.fromMap(Map<String, dynamic> map) {
    return PlaylistCoverUploadResult(
      mediaId: map['mediaId'] as String? ?? '',
      url: map['url'] as String? ?? '',
      mimeType: map['mimeType'] as String? ?? 'image/png',
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Curated nocturnal cover theme presets stored as canonical `preset:<key>`
/// references and rendered natively by `PlaylistCover`.
class PlaylistCoverPreset {
  const PlaylistCoverPreset({
    required this.key,
    required this.label,
    required this.colors,
  });

  final String key;
  final String label;
  final List<int> colors;

  String get artworkRef => 'preset:$key';

  static const List<PlaylistCoverPreset> values = <PlaylistCoverPreset>[
    PlaylistCoverPreset(
      key: 'ultraviolet',
      label: 'Ultraviolet',
      colors: <int>[0xFF5B35B5, 0xFF1D1B3A],
    ),
    PlaylistCoverPreset(
      key: 'midnight_blue',
      label: 'Midnight',
      colors: <int>[0xFF1D4ED8, 0xFF111834],
    ),
    PlaylistCoverPreset(
      key: 'velvet_synth',
      label: 'Velvet',
      colors: <int>[0xFF832A77, 0xFF1E1730],
    ),
    PlaylistCoverPreset(
      key: 'deep_emerald',
      label: 'Emerald',
      colors: <int>[0xFF0E6F5C, 0xFF122128],
    ),
    PlaylistCoverPreset(
      key: 'amber_tape',
      label: 'Amber Tape',
      colors: <int>[0xFF9A4C24, 0xFF211820],
    ),
    PlaylistCoverPreset(
      key: 'obsidian_glow',
      label: 'Obsidian',
      colors: <int>[0xFF34344A, 0xFF12121D],
    ),
  ];

  static PlaylistCoverPreset? fromRef(String? ref) {
    if (ref == null || !ref.startsWith('preset:')) return null;
    final key = ref.substring('preset:'.length);
    for (final preset in values) {
      if (preset.key == key) return preset;
    }
    return null;
  }
}

/// Ordered playable track entry inside a Playlist Details response.
class PlaylistTrackItem {
  const PlaylistTrackItem({
    required this.id,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumId,
    this.albumTitle,
    required this.audioUrl,
    this.artworkUrl,
    this.durationSeconds = 0,
    this.language = 'en',
    this.isLiked = false,
    this.isAiSynthesized = false,
    this.sourceType = AudioSourceType.online,
  });

  final String id;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;
  final String audioUrl;
  final String? artworkUrl;
  final int durationSeconds;
  final String language;
  final bool isLiked;
  final bool isAiSynthesized;
  final AudioSourceType sourceType;

  bool get isLocal => sourceType == AudioSourceType.local;

  String get formattedDuration {
    if (durationSeconds <= 0) return '--:--';
    final minutes = durationSeconds ~/ 60;
    final seconds = durationSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  PlaylistTrackItem copyWith({bool? isLiked}) {
    return PlaylistTrackItem(
      id: id,
      title: title,
      artistId: artistId,
      artistName: artistName,
      albumId: albumId,
      albumTitle: albumTitle,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
      language: language,
      isLiked: isLiked ?? this.isLiked,
      isAiSynthesized: isAiSynthesized,
      sourceType: sourceType,
    );
  }

  TrackModel toTrackModel() {
    return TrackModel(
      id: id,
      title: title,
      artistId: artistId,
      artistName: artistName.isNotEmpty ? artistName : 'Cadence Artist',
      albumId: albumId,
      albumTitle: albumTitle,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
      language: MusicLanguage.fromCode(language),
      sourceType: sourceType,
    );
  }

  factory PlaylistTrackItem.fromMap(Map<String, dynamic> map) {
    return PlaylistTrackItem(
      id: (map['id'] as String?) ?? (map['trackId'] as String?) ?? '',
      title: map['title'] as String? ?? '',
      artistId: map['artistId'] as String? ?? '',
      artistName:
          (map['artistName'] as String?) ??
          (map['subtitle'] as String?) ??
          'Cadence Artist',
      albumId: map['albumId'] as String?,
      albumTitle: map['albumTitle'] as String?,
      audioUrl: map['audioUrl'] as String? ?? '',
      artworkUrl:
          (map['artworkUrl'] as String?) ?? (map['coverUrl'] as String?),
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      language: map['language'] as String? ?? 'en',
      isLiked: map['isLiked'] as bool? ?? false,
      isAiSynthesized: map['isAiSynthesized'] as bool? ?? false,
      sourceType: AudioSourceType.fromCode(map['sourceType'] as String?),
    );
  }
}

/// Complete response payload for `GET /api/v1/playlists/<playlistId>` and
/// playlist mutation responses.
class PlaylistDetailsPayload {
  const PlaylistDetailsPayload({
    required this.playlist,
    required this.tracks,
    required this.canEdit,
    this.totalDurationSeconds = 0,
  });

  final PlaylistModel playlist;
  final List<PlaylistTrackItem> tracks;
  final bool canEdit;
  final int totalDurationSeconds;

  PlaylistDetailsPayload copyWith({
    PlaylistModel? playlist,
    List<PlaylistTrackItem>? tracks,
    bool? canEdit,
    int? totalDurationSeconds,
  }) {
    return PlaylistDetailsPayload(
      playlist: playlist ?? this.playlist,
      tracks: tracks ?? this.tracks,
      canEdit: canEdit ?? this.canEdit,
      totalDurationSeconds: totalDurationSeconds ?? this.totalDurationSeconds,
    );
  }

  factory PlaylistDetailsPayload.fromMap(Map<String, dynamic> map) {
    final rawPlaylist = map['playlist'];
    final playlistMap = rawPlaylist is Map<String, dynamic> ? rawPlaylist : map;
    final rawTracks = map['tracks'];
    final tracks = rawTracks is List
        ? rawTracks
              .whereType<Map<String, dynamic>>()
              .map(PlaylistTrackItem.fromMap)
              .toList(growable: false)
        : const <PlaylistTrackItem>[];
    final parsedPlaylist = PlaylistModel.fromMap(playlistMap);
    final duration =
        (map['totalDurationSeconds'] as num?)?.toInt() ??
        parsedPlaylist.totalDurationSeconds;
    final canEdit = map['canEdit'] as bool? ?? parsedPlaylist.isOwned;

    return PlaylistDetailsPayload(
      playlist: parsedPlaylist,
      tracks: tracks,
      canEdit: canEdit,
      totalDurationSeconds: duration,
    );
  }
}

DateTime? _parseDate(Object? raw) {
  if (raw is DateTime) return raw.toUtc();
  if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw)?.toUtc();
  return null;
}
