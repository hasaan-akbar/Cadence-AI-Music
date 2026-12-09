/// Canonical catalogue track document stored in MongoDB `tracks`.
class CatalogTrackRecord {
  const CatalogTrackRecord({
    required this.trackId,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumId,
    this.albumTitle,
    required this.audioUrl,
    this.artworkUrl,
    this.durationSeconds = 0,
    this.language = 'en',
    this.genres = const <String>[],
    this.categories = const <String>[],
    this.tags = const <String>[],
    this.subtitle,
    this.bpm,
    this.isFeatured = false,
    this.isAiSynthesized = false,
    this.trendingScore = 0,
    this.playCount = 0,
  });

  final String trackId;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;
  final String audioUrl;
  final String? artworkUrl;
  final int durationSeconds;
  final String language;
  final List<String> genres;
  final List<String> categories;
  final List<String> tags;
  final String? subtitle;
  final int? bpm;
  final bool isFeatured;
  final bool isAiSynthesized;
  final int trendingScore;
  final int playCount;

  factory CatalogTrackRecord.fromDocument(Map<String, dynamic> doc) {
    return CatalogTrackRecord(
      trackId: (doc['trackId'] as String?) ?? '',
      title: (doc['title'] as String?) ?? '',
      artistId: (doc['artistId'] as String?) ?? '',
      artistName: (doc['artistName'] as String?) ?? '',
      albumId: doc['albumId'] as String?,
      albumTitle: doc['albumTitle'] as String?,
      audioUrl: (doc['audioUrl'] as String?) ?? '',
      artworkUrl: doc['artworkUrl'] as String?,
      durationSeconds: (doc['durationSeconds'] as num?)?.toInt() ?? 0,
      language: (doc['language'] as String?) ?? 'en',
      genres: _readStringList(doc['genres']),
      categories: _readStringList(doc['categories']),
      tags: _readStringList(doc['tags']),
      subtitle: doc['subtitle'] as String?,
      bpm: (doc['bpm'] as num?)?.toInt(),
      isFeatured: (doc['isFeatured'] as bool?) ?? false,
      isAiSynthesized: (doc['isAiSynthesized'] as bool?) ?? false,
      trendingScore: (doc['trendingScore'] as num?)?.toInt() ?? 0,
      playCount: (doc['playCount'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, Object?> toApiJson({
    bool isLiked = false,
    int? rank,
    String? recommendationReason,
  }) {
    return <String, Object?>{
      'id': trackId,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'audioUrl': audioUrl,
      'artworkUrl': artworkUrl,
      'durationSeconds': durationSeconds,
      'language': language,
      'genres': genres,
      'categories': categories,
      'tags': tags,
      'subtitle': ?subtitle,
      'bpm': ?bpm,
      'isFeatured': isFeatured,
      'isAiSynthesized': isAiSynthesized,
      'playCount': playCount,
      'isLiked': isLiked,
      'rank': ?rank,
      'recommendationReason': ?recommendationReason,
    };
  }

  static List<String> _readStringList(Object? raw) {
    if (raw is! List) return const <String>[];
    return raw.whereType<String>().toList(growable: false);
  }
}

/// Complete response payload for `GET /api/v1/home/feed`.
class HomeFeedResponseModel {
  const HomeFeedResponseModel({
    required this.activeCategory,
    required this.categories,
    required this.featured,
    required this.recentlyPlayed,
    required this.recommended,
    required this.trending,
    required this.insightTitle,
    required this.insightMessage,
    required this.sections,
  });

  final String activeCategory;
  final List<String> categories;
  final Map<String, Object?>? featured;
  final List<Map<String, Object?>> recentlyPlayed;
  final List<Map<String, Object?>> recommended;
  final List<Map<String, Object?>> trending;
  final String insightTitle;
  final String insightMessage;
  final List<Map<String, Object?>> sections;

  Map<String, Object?> toJson() => <String, Object?>{
    'activeCategory': activeCategory,
    'categories': categories,
    'featured': featured,
    'recentlyPlayed': recentlyPlayed,
    'recommended': recommended,
    'trending': trending,
    'insight': <String, Object?>{
      'title': insightTitle,
      'message': insightMessage,
    },
    'sections': sections,
  };
}
