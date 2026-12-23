/// Canonical interaction event types tracked by the Phase 7.5 Personalization
/// and Listening Intelligence Engine.
abstract final class ListeningEventType {
  static const String songPlayed = 'song_played';
  static const String songCompleted = 'song_completed';
  static const String songSkipped = 'song_skipped';
  static const String songLiked = 'song_liked';
  static const String songDisliked = 'song_disliked';
  static const String songAddedToPlaylist = 'song_added_to_playlist';
  static const String artistFollowed = 'artist_followed';
  static const String musicSearched = 'music_searched';
}

/// Privacy-minimal listening interaction payload sent asynchronously to
/// `POST /api/v1/assistant/personalization/events`.
class ListeningEventInput {
  const ListeningEventInput({
    required this.eventType,
    this.trackId,
    this.trackTitle,
    this.artistId,
    this.artistName,
    this.genres = const <String>[],
    this.category,
    this.searchQuery,
    this.listenedSeconds,
    this.occurredAt,
  });

  final String eventType;
  final String? trackId;
  final String? trackTitle;
  final String? artistId;
  final String? artistName;
  final List<String> genres;
  final String? category;
  final String? searchQuery;
  final int? listenedSeconds;
  final DateTime? occurredAt;

  Map<String, dynamic> toApiJson() => <String, dynamic>{
    'eventType': eventType,
    if (trackId != null && trackId!.trim().isNotEmpty) 'trackId': trackId,
    if (trackTitle != null && trackTitle!.trim().isNotEmpty)
      'trackTitle': trackTitle,
    if (artistId != null && artistId!.trim().isNotEmpty) 'artistId': artistId,
    if (artistName != null && artistName!.trim().isNotEmpty)
      'artistName': artistName,
    if (genres.isNotEmpty) 'genres': genres,
    if (category != null && category!.trim().isNotEmpty) 'category': category,
    if (searchQuery != null && searchQuery!.trim().isNotEmpty)
      'searchQuery': searchQuery,
    'listenedSeconds': ?listenedSeconds,
    if (occurredAt != null) 'occurredAt': occurredAt!.toUtc().toIso8601String(),
  };
}

/// Personalized music profile returned by
/// `GET /api/v1/assistant/personalization/profile`.
class UserMusicProfileModel {
  const UserMusicProfileModel({
    this.preferredGenres = const <String>[],
    this.preferredCategories = const <String>[],
    this.favoriteArtistNames = const <String>[],
    this.dislikedTrackIds = const <String>[],
    this.totalEvents = 0,
    this.totalPlays = 0,
    this.completedPlays = 0,
    this.skipCount = 0,
    this.completionRate = 0.0,
  });

  final List<String> preferredGenres;
  final List<String> preferredCategories;
  final List<String> favoriteArtistNames;
  final List<String> dislikedTrackIds;
  final int totalEvents;
  final int totalPlays;
  final int completedPlays;
  final int skipCount;
  final double completionRate;

  factory UserMusicProfileModel.fromMap(Map<String, dynamic> map) {
    final patterns = map['listeningPatterns'] is Map
        ? Map<String, dynamic>.from(map['listeningPatterns'] as Map)
        : const <String, dynamic>{};
    final rawArtists = map['favoriteArtists'];
    return UserMusicProfileModel(
      preferredGenres: map['preferredGenres'] is List
          ? (map['preferredGenres'] as List)
                .whereType<String>()
                .toList(growable: false)
          : const <String>[],
      preferredCategories: map['preferredCategories'] is List
          ? (map['preferredCategories'] as List)
                .whereType<String>()
                .toList(growable: false)
          : const <String>[],
      favoriteArtistNames: rawArtists is List
          ? rawArtists
                .whereType<Map>()
                .map((a) => (a['artistName'] as String?) ?? '')
                .where((n) => n.isNotEmpty)
                .toList(growable: false)
          : const <String>[],
      dislikedTrackIds: map['dislikedTrackIds'] is List
          ? (map['dislikedTrackIds'] as List)
                .whereType<String>()
                .toList(growable: false)
          : const <String>[],
      totalEvents: (patterns['totalEvents'] as num?)?.toInt() ?? 0,
      totalPlays: (patterns['totalPlays'] as num?)?.toInt() ?? 0,
      completedPlays: (patterns['completedPlays'] as num?)?.toInt() ?? 0,
      skipCount: (patterns['skipCount'] as num?)?.toInt() ?? 0,
      completionRate: (patterns['completionRate'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Personal music insights returned by
/// `GET /api/v1/assistant/personalization/insights`.
class PersonalMusicInsightsModel {
  const PersonalMusicInsightsModel({
    this.windowDays = 30,
    this.hasData = false,
    this.totalInteractions = 0,
    this.mostPlayedArtists = const <Map<String, dynamic>>[],
    this.favoriteGenres = const <Map<String, dynamic>>[],
    this.mostListenedTracks = const <Map<String, dynamic>>[],
    this.listeningActivityOverTime = const <Map<String, dynamic>>[],
    this.recentlyDiscoveredMusic = const <Map<String, dynamic>>[],
  });

  final int windowDays;
  final bool hasData;
  final int totalInteractions;
  final List<Map<String, dynamic>> mostPlayedArtists;
  final List<Map<String, dynamic>> favoriteGenres;
  final List<Map<String, dynamic>> mostListenedTracks;
  final List<Map<String, dynamic>> listeningActivityOverTime;
  final List<Map<String, dynamic>> recentlyDiscoveredMusic;

  factory PersonalMusicInsightsModel.fromMap(Map<String, dynamic> map) {
    List<Map<String, dynamic>> parseList(Object? raw) {
      if (raw is! List) return const <Map<String, dynamic>>[];
      return raw
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList(growable: false);
    }

    return PersonalMusicInsightsModel(
      windowDays: (map['windowDays'] as num?)?.toInt() ?? 30,
      hasData: (map['hasData'] as bool?) ?? false,
      totalInteractions: (map['totalInteractions'] as num?)?.toInt() ?? 0,
      mostPlayedArtists: parseList(map['mostPlayedArtists']),
      favoriteGenres: parseList(map['favoriteGenres']),
      mostListenedTracks: parseList(map['mostListenedTracks']),
      listeningActivityOverTime: parseList(map['listeningActivityOverTime']),
      recentlyDiscoveredMusic: parseList(map['recentlyDiscoveredMusic']),
    );
  }
}
