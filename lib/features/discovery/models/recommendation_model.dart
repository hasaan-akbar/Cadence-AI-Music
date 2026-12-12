import '../../music_player/models/track_model.dart';

/// Represents a personalized music discovery recommendation returned by
/// `GET /api/v1/discovery/recommendations`.
class RecommendationModel {
  const RecommendationModel({
    required this.id,
    required this.trackId,
    required this.title,
    required this.reason,
    this.matchScore = 0.0,
    this.artistId = '',
    this.artistName = '',
    this.albumId,
    this.albumTitle,
    this.audioUrl = '',
    this.artworkUrl,
    this.durationSeconds = 0,
    this.genres = const <String>[],
    this.tags = const <String>[],
    this.bpm,
    this.isAiSynthesized = false,
    this.playCount = 0,
    this.isLiked = false,
  });

  final String id;
  final String trackId;
  final String title;
  final String reason;
  final double matchScore;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;
  final String audioUrl;
  final String? artworkUrl;
  final int durationSeconds;
  final List<String> genres;
  final List<String> tags;
  final int? bpm;
  final bool isAiSynthesized;
  final int playCount;
  final bool isLiked;

  bool get hasStemSupport =>
      isAiSynthesized || tags.any((t) => t.toLowerCase().contains('stem'));

  String get formattedDuration {
    if (durationSeconds <= 0) return '--:--';
    final minutes = durationSeconds ~/ 60;
    final seconds = durationSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  RecommendationModel copyWith({bool? isLiked}) {
    return RecommendationModel(
      id: id,
      trackId: trackId,
      title: title,
      reason: reason,
      matchScore: matchScore,
      artistId: artistId,
      artistName: artistName,
      albumId: albumId,
      albumTitle: albumTitle,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
      genres: genres,
      tags: tags,
      bpm: bpm,
      isAiSynthesized: isAiSynthesized,
      playCount: playCount,
      isLiked: isLiked ?? this.isLiked,
    );
  }

  /// Converts this recommendation into a playable [TrackModel] for
  /// `PlayerProvider` and `QueueProvider`.
  TrackModel toTrackModel() {
    return TrackModel(
      id: trackId,
      title: title,
      artistId: artistId,
      artistName: artistName.isEmpty ? 'Cadence Artist' : artistName,
      albumId: albumId,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
    );
  }

  factory RecommendationModel.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    final rawTags = map['tags'];
    return RecommendationModel(
      id: map['id'] as String? ?? '',
      trackId: map['trackId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      reason: map['reason'] as String? ?? '',
      matchScore: (map['matchScore'] as num?)?.toDouble() ?? 0.0,
      artistId: map['artistId'] as String? ?? '',
      artistName: map['artistName'] as String? ?? '',
      albumId: map['albumId'] as String?,
      albumTitle: map['albumTitle'] as String?,
      audioUrl: map['audioUrl'] as String? ?? '',
      artworkUrl: map['artworkUrl'] as String?,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      tags: rawTags is List
          ? rawTags.whereType<String>().toList(growable: false)
          : const <String>[],
      bpm: (map['bpm'] as num?)?.toInt(),
      isAiSynthesized: map['isAiSynthesized'] as bool? ?? false,
      playCount: (map['playCount'] as num?)?.toInt() ?? 0,
      isLiked: map['isLiked'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'trackId': trackId,
      'title': title,
      'reason': reason,
      'matchScore': matchScore,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'audioUrl': audioUrl,
      'artworkUrl': artworkUrl,
      'durationSeconds': durationSeconds,
      'genres': genres,
      'tags': tags,
      'bpm': bpm,
      'isAiSynthesized': isAiSynthesized,
      'playCount': playCount,
      'isLiked': isLiked,
    };
  }
}

/// Summary metadata for the Recommended Flow hero card computed from actual
/// ranked recommendations (SRS §8.2 — sum of known durations, no fake stats).
class RecommendedFlowSummary {
  const RecommendedFlowSummary({
    this.title = 'Personalized Flow Session',
    this.moodLabel = 'All',
    this.averageBpm,
    this.totalDurationSeconds = 0,
    this.trackCount = 0,
    this.hasListeningHistory = false,
    this.likedCount = 0,
  });

  final String title;
  final String moodLabel;
  final int? averageBpm;
  final int totalDurationSeconds;
  final int trackCount;
  final bool hasListeningHistory;
  final int likedCount;

  String get formattedTotalDuration {
    if (totalDurationSeconds <= 0) return '';
    final totalMinutes = (totalDurationSeconds / 60).ceil();
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (hours > 0) {
      return '${hours}h ${mins}m';
    }
    return '${totalMinutes}m';
  }

  factory RecommendedFlowSummary.fromMap(
    Map<String, dynamic>? map, {
    required List<RecommendationModel> fallbackRecommendations,
    required List<String> favoriteGenres,
    required String activeCategory,
  }) {
    if (map != null) {
      return RecommendedFlowSummary(
        title: map['title'] as String? ?? 'Personalized Flow Session',
        moodLabel: map['moodLabel'] as String? ?? activeCategory,
        averageBpm: (map['averageBpm'] as num?)?.toInt(),
        totalDurationSeconds:
            (map['totalDurationSeconds'] as num?)?.toInt() ?? 0,
        trackCount:
            (map['trackCount'] as num?)?.toInt() ??
            fallbackRecommendations.length,
        hasListeningHistory: map['hasListeningHistory'] as bool? ?? false,
        likedCount: (map['likedCount'] as num?)?.toInt() ?? 0,
      );
    }

    final totalSeconds = fallbackRecommendations.fold<int>(
      0,
      (sum, item) =>
          sum + (item.durationSeconds > 0 ? item.durationSeconds : 0),
    );
    final bpms = fallbackRecommendations
        .map((r) => r.bpm)
        .whereType<int>()
        .where((b) => b > 0)
        .toList(growable: false);
    final avgBpm = bpms.isEmpty
        ? null
        : (bpms.reduce((a, b) => a + b) / bpms.length).round();

    return RecommendedFlowSummary(
      title: favoriteGenres.isNotEmpty
          ? '${favoriteGenres.first} Flow Session'
          : 'Personalized Flow Session',
      moodLabel: favoriteGenres.isNotEmpty
          ? favoriteGenres.take(2).join(' & ')
          : activeCategory,
      averageBpm: avgBpm,
      totalDurationSeconds: totalSeconds,
      trackCount: fallbackRecommendations.length,
    );
  }
}

/// Daily Sound Archetype tile computed from available catalog categories.
class DailyArchetypeSummary {
  const DailyArchetypeSummary({
    required this.title,
    required this.subtitle,
    required this.category,
    required this.badge,
    this.trackCount = 0,
  });

  final String title;
  final String subtitle;
  final String category;
  final String badge;
  final int trackCount;

  factory DailyArchetypeSummary.fromMap(Map<String, dynamic> map) {
    return DailyArchetypeSummary(
      title: map['title'] as String? ?? '',
      subtitle: map['subtitle'] as String? ?? '',
      category: map['category'] as String? ?? 'All',
      badge: map['badge'] as String? ?? '',
      trackCount: (map['trackCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Recommended artist derived from ranked catalog recommendations.
class SimilarArtistRecommendation {
  const SimilarArtistRecommendation({
    required this.artistId,
    required this.name,
    required this.genre,
    required this.reason,
    this.artworkUrl,
  });

  final String artistId;
  final String name;
  final String genre;
  final String reason;
  final String? artworkUrl;

  factory SimilarArtistRecommendation.fromMap(Map<String, dynamic> map) {
    return SimilarArtistRecommendation(
      artistId: map['artistId'] as String? ?? '',
      name: map['name'] as String? ?? '',
      genre: map['genre'] as String? ?? 'Artist',
      reason: map['reason'] as String? ?? '',
      artworkUrl: map['artworkUrl'] as String?,
    );
  }
}

/// Recommended album derived from ranked catalog recommendations.
class RecommendedAlbumItem {
  const RecommendedAlbumItem({
    required this.albumId,
    required this.title,
    required this.artistName,
    this.artworkUrl,
  });

  final String albumId;
  final String title;
  final String artistName;
  final String? artworkUrl;

  factory RecommendedAlbumItem.fromMap(Map<String, dynamic> map) {
    return RecommendedAlbumItem(
      albumId: map['albumId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      artistName: map['artistName'] as String? ?? '',
      artworkUrl: map['artworkUrl'] as String?,
    );
  }
}

/// Complete response payload parsed from `GET /api/v1/discovery/recommendations`.
class DiscoveryRecommendationsPayload {
  const DiscoveryRecommendationsPayload({
    this.activeCategory = 'All',
    this.activeMood,
    this.categories = defaultCategories,
    this.favoriteGenres = const <String>[],
    this.flowSummary = const RecommendedFlowSummary(),
    this.dailyArchetypes = const <DailyArchetypeSummary>[],
    this.similarArtists = const <SimilarArtistRecommendation>[],
    this.recommendedAlbums = const <RecommendedAlbumItem>[],
    this.recommendations = const <RecommendationModel>[],
  });

  static const List<String> defaultCategories = <String>[
    'All',
    'AI Curated',
    'Energy & Focus',
    'Late Night',
    'Chill',
  ];

  final String activeCategory;
  final String? activeMood;
  final List<String> categories;
  final List<String> favoriteGenres;
  final RecommendedFlowSummary flowSummary;
  final List<DailyArchetypeSummary> dailyArchetypes;
  final List<SimilarArtistRecommendation> similarArtists;
  final List<RecommendedAlbumItem> recommendedAlbums;
  final List<RecommendationModel> recommendations;

  factory DiscoveryRecommendationsPayload.fromResponse(
    Map<String, dynamic> response,
  ) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawCategories = data['categories'];
    final rawGenres = data['favoriteGenres'];
    final rawList = data['recommendations'] as Iterable? ?? const <dynamic>[];
    final rawArchetypes = data['dailyArchetypes'] as Iterable?;
    final rawArtists = data['similarArtists'] as Iterable?;
    final rawAlbums = data['recommendedAlbums'] as Iterable?;

    final activeCategory = data['activeCategory'] as String? ?? 'All';
    final favoriteGenres = rawGenres is List
        ? rawGenres.whereType<String>().toList(growable: false)
        : const <String>[];
    final recs = rawList
        .whereType<Map<String, dynamic>>()
        .map(RecommendationModel.fromMap)
        .toList(growable: false);

    final parsedArtists = rawArtists != null
        ? rawArtists
              .whereType<Map<String, dynamic>>()
              .map(SimilarArtistRecommendation.fromMap)
              .where((a) => a.artistId.isNotEmpty)
              .toList(growable: false)
        : _deriveArtistsFromRecommendations(recs);

    final parsedAlbums = rawAlbums != null
        ? rawAlbums
              .whereType<Map<String, dynamic>>()
              .map(RecommendedAlbumItem.fromMap)
              .where((a) => a.albumId.isNotEmpty)
              .toList(growable: false)
        : _deriveAlbumsFromRecommendations(recs);

    final parsedArchetypes = rawArchetypes != null
        ? rawArchetypes
              .whereType<Map<String, dynamic>>()
              .map(DailyArchetypeSummary.fromMap)
              .toList(growable: false)
        : const <DailyArchetypeSummary>[];

    return DiscoveryRecommendationsPayload(
      activeCategory: activeCategory,
      activeMood: data['activeMood'] as String?,
      categories: rawCategories is List && rawCategories.isNotEmpty
          ? rawCategories.whereType<String>().toList(growable: false)
          : defaultCategories,
      favoriteGenres: favoriteGenres,
      flowSummary: RecommendedFlowSummary.fromMap(
        data['flowSummary'] as Map<String, dynamic>?,
        fallbackRecommendations: recs,
        favoriteGenres: favoriteGenres,
        activeCategory: activeCategory,
      ),
      dailyArchetypes: parsedArchetypes,
      similarArtists: parsedArtists,
      recommendedAlbums: parsedAlbums,
      recommendations: recs,
    );
  }

  static List<SimilarArtistRecommendation> _deriveArtistsFromRecommendations(
    List<RecommendationModel> recs,
  ) {
    final seen = <String>{};
    final result = <SimilarArtistRecommendation>[];
    for (final rec in recs) {
      if (rec.artistId.isEmpty || !seen.add(rec.artistId)) continue;
      result.add(
        SimilarArtistRecommendation(
          artistId: rec.artistId,
          name: rec.artistName.isNotEmpty ? rec.artistName : 'Cadence Artist',
          genre: rec.genres.isNotEmpty ? rec.genres.first : 'Artist',
          reason: rec.reason,
          artworkUrl: rec.artworkUrl,
        ),
      );
      if (result.length >= 4) break;
    }
    return result;
  }

  static List<RecommendedAlbumItem> _deriveAlbumsFromRecommendations(
    List<RecommendationModel> recs,
  ) {
    final seen = <String>{};
    final result = <RecommendedAlbumItem>[];
    for (final rec in recs) {
      final albumId = rec.albumId;
      if (albumId == null || albumId.isEmpty || !seen.add(albumId)) continue;
      result.add(
        RecommendedAlbumItem(
          albumId: albumId,
          title: rec.albumTitle ?? rec.title,
          artistName: rec.artistName,
          artworkUrl: rec.artworkUrl,
        ),
      );
      if (result.length >= 4) break;
    }
    return result;
  }
}
