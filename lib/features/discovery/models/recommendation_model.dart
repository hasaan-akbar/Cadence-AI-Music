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
    this.audioUrl = '',
    this.artworkUrl,
    this.durationSeconds = 0,
    this.genres = const <String>[],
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
  final String audioUrl;
  final String? artworkUrl;
  final int durationSeconds;
  final List<String> genres;
  final int playCount;
  final bool isLiked;

  String get formattedDuration {
    if (durationSeconds <= 0) return '--:--';
    final minutes = durationSeconds ~/ 60;
    final seconds = durationSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  /// Converts this recommendation into a playable [TrackModel] for
  /// `PlayerProvider` and `QueueProvider`.
  TrackModel toTrackModel() {
    return TrackModel(
      id: trackId,
      title: title,
      artistId: artistId,
      artistName: artistName.isEmpty ? 'Cadence Artist' : artistName,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
    );
  }

  factory RecommendationModel.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    return RecommendationModel(
      id: map['id'] as String? ?? '',
      trackId: map['trackId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      reason: map['reason'] as String? ?? '',
      matchScore: (map['matchScore'] as num?)?.toDouble() ?? 0.0,
      artistId: map['artistId'] as String? ?? '',
      artistName: map['artistName'] as String? ?? '',
      audioUrl: map['audioUrl'] as String? ?? '',
      artworkUrl: map['artworkUrl'] as String?,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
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
      'audioUrl': audioUrl,
      'artworkUrl': artworkUrl,
      'durationSeconds': durationSeconds,
      'genres': genres,
      'playCount': playCount,
      'isLiked': isLiked,
    };
  }
}

/// Complete response payload parsed from `GET /api/v1/discovery/recommendations`.
class DiscoveryRecommendationsPayload {
  const DiscoveryRecommendationsPayload({
    this.activeCategory = 'All',
    this.categories = defaultCategories,
    this.favoriteGenres = const <String>[],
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
  final List<String> categories;
  final List<String> favoriteGenres;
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

    return DiscoveryRecommendationsPayload(
      activeCategory: data['activeCategory'] as String? ?? 'All',
      categories: rawCategories is List && rawCategories.isNotEmpty
          ? rawCategories.whereType<String>().toList(growable: false)
          : defaultCategories,
      favoriteGenres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      recommendations: rawList
          .whereType<Map<String, dynamic>>()
          .map(RecommendationModel.fromMap)
          .toList(growable: false),
    );
  }
}
