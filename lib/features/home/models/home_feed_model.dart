import '../../music_player/models/track_model.dart';
import 'home_section_model.dart';

/// Playable track item enriched with Home Discovery metadata from the backend.
class HomeTrackItem {
  const HomeTrackItem({
    required this.track,
    this.genres = const <String>[],
    this.categories = const <String>[],
    this.tags = const <String>[],
    this.subtitle,
    this.bpm,
    this.isFeatured = false,
    this.isAiSynthesized = false,
    this.playCount = 0,
    this.isLiked = false,
    this.rank,
    this.recommendationReason,
  });

  final TrackModel track;
  final List<String> genres;
  final List<String> categories;
  final List<String> tags;
  final String? subtitle;
  final int? bpm;
  final bool isFeatured;
  final bool isAiSynthesized;
  final int playCount;
  final bool isLiked;
  final int? rank;
  final String? recommendationReason;

  String get id => track.id;
  String get title => track.title;
  String get artistName => track.artistName;

  String get formattedDuration {
    final total = track.durationSeconds;
    if (total <= 0) return '--:--';
    final minutes = total ~/ 60;
    final seconds = total % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  String get formattedPlayCount {
    if (playCount >= 1000000) {
      return '${(playCount / 1000000).toStringAsFixed(1)}M';
    }
    if (playCount >= 1000) {
      return '${(playCount / 1000).round()}K';
    }
    return '$playCount';
  }

  HomeTrackItem copyWith({bool? isLiked, int? playCount}) {
    return HomeTrackItem(
      track: track,
      genres: genres,
      categories: categories,
      tags: tags,
      subtitle: subtitle,
      bpm: bpm,
      isFeatured: isFeatured,
      isAiSynthesized: isAiSynthesized,
      playCount: playCount ?? this.playCount,
      isLiked: isLiked ?? this.isLiked,
      rank: rank,
      recommendationReason: recommendationReason,
    );
  }

  factory HomeTrackItem.fromMap(Map<String, dynamic> map) {
    return HomeTrackItem(
      track: TrackModel.fromMap(map),
      genres: _stringList(map['genres']),
      categories: _stringList(map['categories']),
      tags: _stringList(map['tags']),
      subtitle: map['subtitle'] as String?,
      bpm: (map['bpm'] as num?)?.toInt(),
      isFeatured: map['isFeatured'] as bool? ?? false,
      isAiSynthesized: map['isAiSynthesized'] as bool? ?? false,
      playCount: (map['playCount'] as num?)?.toInt() ?? 0,
      isLiked: map['isLiked'] as bool? ?? false,
      rank: (map['rank'] as num?)?.toInt(),
      recommendationReason: map['recommendationReason'] as String?,
    );
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const <String>[];
    return raw.whereType<String>().toList(growable: false);
  }
}

/// Summary insight shown at the bottom of the Home Discovery feed.
class HomeInsightModel {
  const HomeInsightModel({required this.title, required this.message});

  final String title;
  final String message;

  factory HomeInsightModel.fromMap(Map<String, dynamic> map) {
    return HomeInsightModel(
      title: map['title'] as String? ?? 'Listening Profile Insight',
      message: map['message'] as String? ?? '',
    );
  }
}

/// Complete Home / Music Discovery payload returned by `GET /api/v1/home/feed`.
class HomeFeedModel {
  const HomeFeedModel({
    this.activeCategory = 'All',
    this.categories = defaultCategories,
    this.featured,
    this.recentlyPlayed = const <HomeTrackItem>[],
    this.recommended = const <HomeTrackItem>[],
    this.trending = const <HomeTrackItem>[],
    this.insight,
    this.sections = const <HomeSectionModel>[],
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
  final HomeTrackItem? featured;
  final List<HomeTrackItem> recentlyPlayed;
  final List<HomeTrackItem> recommended;
  final List<HomeTrackItem> trending;
  final HomeInsightModel? insight;
  final List<HomeSectionModel> sections;

  bool get isEmpty =>
      featured == null &&
      recentlyPlayed.isEmpty &&
      recommended.isEmpty &&
      trending.isEmpty;

  HomeFeedModel copyWith({
    String? activeCategory,
    List<String>? categories,
    HomeTrackItem? featured,
    List<HomeTrackItem>? recentlyPlayed,
    List<HomeTrackItem>? recommended,
    List<HomeTrackItem>? trending,
    HomeInsightModel? insight,
    List<HomeSectionModel>? sections,
  }) {
    return HomeFeedModel(
      activeCategory: activeCategory ?? this.activeCategory,
      categories: categories ?? this.categories,
      featured: featured ?? this.featured,
      recentlyPlayed: recentlyPlayed ?? this.recentlyPlayed,
      recommended: recommended ?? this.recommended,
      trending: trending ?? this.trending,
      insight: insight ?? this.insight,
      sections: sections ?? this.sections,
    );
  }

  factory HomeFeedModel.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;

    final rawCategories = data['categories'];
    final categories = rawCategories is List && rawCategories.isNotEmpty
        ? rawCategories.whereType<String>().toList(growable: false)
        : defaultCategories;

    final rawFeatured = data['featured'];
    final featured = rawFeatured is Map<String, dynamic>
        ? HomeTrackItem.fromMap(rawFeatured)
        : null;

    final rawInsight = data['insight'];
    final insight = rawInsight is Map<String, dynamic>
        ? HomeInsightModel.fromMap(rawInsight)
        : null;

    return HomeFeedModel(
      activeCategory: data['activeCategory'] as String? ?? 'All',
      categories: categories,
      featured: featured,
      recentlyPlayed: _parseTracks(data['recentlyPlayed']),
      recommended: _parseTracks(data['recommended']),
      trending: _parseTracks(data['trending']),
      insight: insight,
      sections: _parseSections(data['sections']),
    );
  }

  static List<HomeTrackItem> _parseTracks(Object? raw) {
    if (raw is! List) return const <HomeTrackItem>[];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(HomeTrackItem.fromMap)
        .toList(growable: false);
  }

  static List<HomeSectionModel> _parseSections(Object? raw) {
    if (raw is! List) return const <HomeSectionModel>[];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(HomeSectionModel.fromMap)
        .toList(growable: false);
  }
}
