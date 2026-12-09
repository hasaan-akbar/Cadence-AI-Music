/// Unified search result item returned by `GET /api/v1/search`.
class SearchItemModel {
  const SearchItemModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.type,
    this.imageUrl,
    this.artistId,
    this.artistName,
    this.albumId,
    this.audioUrl,
    this.durationSeconds = 0,
    this.genres = const <String>[],
    this.tags = const <String>[],
    this.moods = const <String>[],
    this.bpm,
    this.tuningHz,
    this.releaseYear,
    this.isAiSynthesized = false,
    this.isLossless = false,
    this.isInstrumental = false,
    this.popularityScore = 0,
  });

  final String id;
  final String title;
  final String subtitle;
  final String type; // track | artist | album | playlist
  final String? imageUrl;
  final String? artistId;
  final String? artistName;
  final String? albumId;
  final String? audioUrl;
  final int durationSeconds;
  final List<String> genres;
  final List<String> tags;
  final List<String> moods;
  final int? bpm;
  final int? tuningHz;
  final int? releaseYear;
  final bool isAiSynthesized;
  final bool isLossless;
  final bool isInstrumental;
  final int popularityScore;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'type': type,
    'imageUrl': imageUrl,
    'artistId': ?artistId,
    'artistName': ?artistName,
    'albumId': ?albumId,
    'audioUrl': ?audioUrl,
    'durationSeconds': durationSeconds,
    'genres': genres,
    'tags': tags,
    'moods': moods,
    'bpm': ?bpm,
    'tuningHz': ?tuningHz,
    'releaseYear': ?releaseYear,
    'isAiSynthesized': isAiSynthesized,
    'isLossless': isLossless,
    'isInstrumental': isInstrumental,
    'popularityScore': popularityScore,
  };
}

/// Filter criteria forwarded from `GET /api/v1/search` to repository queries.
class SearchTrackCriteria {
  const SearchTrackCriteria({
    this.genre,
    this.minBpm,
    this.maxBpm,
    this.tuningHz,
    this.aiOnly = false,
    this.losslessOnly = false,
    this.instrumentalOnly = false,
    this.moods = const <String>[],
    this.timeline,
    this.requiredTags = const <String>[],
  });

  final String? genre;
  final int? minBpm;
  final int? maxBpm;
  final int? tuningHz;
  final bool aiOnly;
  final bool losslessOnly;
  final bool instrumentalOnly;
  final List<String> moods;
  final String? timeline; // anytime | this_year | last_30d | 2020_2023
  final List<String> requiredTags;

  bool get hasTrackFilters =>
      (genre != null && genre!.isNotEmpty) ||
      minBpm != null ||
      maxBpm != null ||
      tuningHz != null ||
      aiOnly ||
      losslessOnly ||
      instrumentalOnly ||
      moods.isNotEmpty ||
      (timeline != null && timeline != 'anytime') ||
      requiredTags.isNotEmpty;
}

/// Persisted user recent search entry stored in MongoDB `recent_searches`.
class RecentSearchRecord {
  const RecentSearchRecord({
    required this.searchId,
    required this.userId,
    required this.query,
    required this.category,
    required this.createdAt,
  });

  final String searchId;
  final String userId;
  final String query;
  final String category;
  final DateTime createdAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': searchId,
    'query': query,
    'category': category,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };
}
