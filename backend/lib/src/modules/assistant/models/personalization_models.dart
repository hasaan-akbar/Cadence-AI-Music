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

  static const Set<String> all = <String>{
    songPlayed,
    songCompleted,
    songSkipped,
    songLiked,
    songDisliked,
    songAddedToPlaylist,
    artistFollowed,
    musicSearched,
  };
}

/// Privacy-minimal owner-scoped listening interaction event stored in MongoDB
/// `personalization_events`. Never stores PII, IP addresses, or device IDs.
class ListeningInteractionEvent {
  const ListeningInteractionEvent({
    required this.eventId,
    required this.userId,
    required this.eventType,
    required this.occurredAt,
    this.trackId,
    this.trackTitle,
    this.artistId,
    this.artistName,
    this.genres = const <String>[],
    this.category,
    this.searchQuery,
    this.listenedSeconds,
  });

  final String eventId;
  final String userId;
  final String eventType;
  final DateTime occurredAt;
  final String? trackId;
  final String? trackTitle;
  final String? artistId;
  final String? artistName;
  final List<String> genres;
  final String? category;
  final String? searchQuery;
  final int? listenedSeconds;

  factory ListeningInteractionEvent.fromDocument(Map<String, dynamic> doc) {
    final rawOccurred = doc['occurredAt'];
    final occurredAt = rawOccurred is DateTime
        ? rawOccurred.toUtc()
        : (rawOccurred is String
              ? DateTime.tryParse(rawOccurred)?.toUtc() ??
                    DateTime.now().toUtc()
              : DateTime.now().toUtc());
    final rawGenres = doc['genres'];
    return ListeningInteractionEvent(
      eventId: (doc['eventId'] as String?) ?? '',
      userId: (doc['userId'] as String?) ?? '',
      eventType: (doc['eventType'] as String?) ?? ListeningEventType.songPlayed,
      occurredAt: occurredAt,
      trackId: doc['trackId'] as String?,
      trackTitle: doc['trackTitle'] as String?,
      artistId: doc['artistId'] as String?,
      artistName: doc['artistName'] as String?,
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      category: doc['category'] as String?,
      searchQuery: doc['searchQuery'] as String?,
      listenedSeconds: (doc['listenedSeconds'] as num?)?.toInt(),
    );
  }

  Map<String, dynamic> toDocument() {
    return <String, dynamic>{
      'eventId': eventId,
      'userId': userId,
      'eventType': eventType,
      'occurredAt': occurredAt.toUtc(),
      if (trackId != null) 'trackId': trackId,
      if (trackTitle != null) 'trackTitle': trackTitle,
      if (artistId != null) 'artistId': artistId,
      if (artistName != null) 'artistName': artistName,
      if (genres.isNotEmpty) 'genres': genres,
      if (category != null) 'category': category,
      if (searchQuery != null) 'searchQuery': searchQuery,
      if (listenedSeconds != null) 'listenedSeconds': listenedSeconds,
    };
  }
}

/// Aggregated artist affinity summary computed strictly from real user events.
class ArtistAffinitySummary {
  const ArtistAffinitySummary({
    required this.artistId,
    required this.artistName,
    required this.playCount,
    required this.affinityScore,
  });

  final String artistId;
  final String artistName;
  final int playCount;
  final double affinityScore;

  Map<String, Object?> toJson() => <String, Object?>{
    'artistId': artistId,
    'artistName': artistName,
    'playCount': playCount,
    'affinityScore': double.parse(affinityScore.toStringAsFixed(2)),
  };
}

/// Aggregated track activity summary computed strictly from real user events.
class TrackActivitySummary {
  const TrackActivitySummary({
    required this.trackId,
    required this.title,
    required this.artistName,
    required this.playCount,
    this.isLiked = false,
    this.lastPlayedAt,
  });

  final String trackId;
  final String title;
  final String artistName;
  final int playCount;
  final bool isLiked;
  final DateTime? lastPlayedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'trackId': trackId,
    'title': title,
    'artistName': artistName,
    'playCount': playCount,
    'isLiked': isLiked,
    if (lastPlayedAt != null)
      'lastPlayedAt': lastPlayedAt!.toUtc().toIso8601String(),
  };
}

/// Daily listening activity bucket for time-series insights.
class PersonalizationActivityBucket {
  const PersonalizationActivityBucket({
    required this.date,
    required this.playCount,
    required this.completedCount,
    required this.skipCount,
  });

  final String date; // YYYY-MM-DD (UTC)
  final int playCount;
  final int completedCount;
  final int skipCount;

  Map<String, Object?> toJson() => <String, Object?>{
    'date': date,
    'playCount': playCount,
    'completedCount': completedCount,
    'skipCount': skipCount,
  };
}

/// Personalized user music profile aggregated from genuine user interactions
/// and explicit preferences (Phase 7.5).
class UserMusicProfile {
  const UserMusicProfile({
    required this.userId,
    this.preferredGenres = const <String>[],
    this.favoriteArtists = const <ArtistAffinitySummary>[],
    this.favoriteTracks = const <TrackActivitySummary>[],
    this.recentlyPlayedTracks = const <TrackActivitySummary>[],
    this.frequentlyPlayedTracks = const <TrackActivitySummary>[],
    this.preferredCategories = const <String>[],
    this.dislikedTrackIds = const <String>[],
    this.repeatedlySkippedTrackIds = const <String>[],
    this.artistAffinityScores = const <String, double>{},
    this.genreAffinityScores = const <String, double>{},
    this.totalEvents = 0,
    this.totalPlays = 0,
    this.completedPlays = 0,
    this.skipCount = 0,
    this.peakHourUtc,
  });

  final String userId;
  final List<String> preferredGenres;
  final List<ArtistAffinitySummary> favoriteArtists;
  final List<TrackActivitySummary> favoriteTracks;
  final List<TrackActivitySummary> recentlyPlayedTracks;
  final List<TrackActivitySummary> frequentlyPlayedTracks;
  final List<String> preferredCategories;
  final List<String> dislikedTrackIds;
  final List<String> repeatedlySkippedTrackIds;
  final Map<String, double> artistAffinityScores;
  final Map<String, double> genreAffinityScores;
  final int totalEvents;
  final int totalPlays;
  final int completedPlays;
  final int skipCount;
  final int? peakHourUtc;

  double get completionRate =>
      totalPlays > 0 ? (completedPlays / totalPlays).clamp(0.0, 1.0) : 0.0;

  Map<String, Object?> toJson() => <String, Object?>{
    'userId': userId,
    'preferredGenres': preferredGenres,
    'favoriteArtists': favoriteArtists
        .map((a) => a.toJson())
        .toList(growable: false),
    'favoriteTracks': favoriteTracks
        .map((t) => t.toJson())
        .toList(growable: false),
    'recentlyPlayedTracks': recentlyPlayedTracks
        .map((t) => t.toJson())
        .toList(growable: false),
    'frequentlyPlayedTracks': frequentlyPlayedTracks
        .map((t) => t.toJson())
        .toList(growable: false),
    'preferredCategories': preferredCategories,
    'dislikedTrackIds': dislikedTrackIds,
    'repeatedlySkippedTrackIds': repeatedlySkippedTrackIds,
    'listeningPatterns': <String, Object?>{
      'totalEvents': totalEvents,
      'totalPlays': totalPlays,
      'completedPlays': completedPlays,
      'skipCount': skipCount,
      'completionRate': double.parse(completionRate.toStringAsFixed(3)),
      if (peakHourUtc != null) 'peakHourUtc': peakHourUtc,
    },
  };
}

/// Personal music intelligence insights computed strictly from collected data.
class PersonalMusicInsights {
  const PersonalMusicInsights({
    required this.windowDays,
    this.mostPlayedArtists = const <ArtistAffinitySummary>[],
    this.favoriteGenres = const <Map<String, Object?>>[],
    this.mostListenedTracks = const <TrackActivitySummary>[],
    this.listeningActivityOverTime = const <PersonalizationActivityBucket>[],
    this.recentlyDiscoveredMusic = const <TrackActivitySummary>[],
    this.totalInteractions = 0,
    this.hasData = false,
  });

  final int windowDays;
  final List<ArtistAffinitySummary> mostPlayedArtists;
  final List<Map<String, Object?>> favoriteGenres;
  final List<TrackActivitySummary> mostListenedTracks;
  final List<PersonalizationActivityBucket> listeningActivityOverTime;
  final List<TrackActivitySummary> recentlyDiscoveredMusic;
  final int totalInteractions;
  final bool hasData;

  Map<String, Object?> toJson() => <String, Object?>{
    'windowDays': windowDays,
    'hasData': hasData,
    'totalInteractions': totalInteractions,
    'mostPlayedArtists': mostPlayedArtists
        .map((a) => a.toJson())
        .toList(growable: false),
    'favoriteGenres': favoriteGenres,
    'mostListenedTracks': mostListenedTracks
        .map((t) => t.toJson())
        .toList(growable: false),
    'listeningActivityOverTime': listeningActivityOverTime
        .map((b) => b.toJson())
        .toList(growable: false),
    'recentlyDiscoveredMusic': recentlyDiscoveredMusic
        .map((t) => t.toJson())
        .toList(growable: false),
  };
}
