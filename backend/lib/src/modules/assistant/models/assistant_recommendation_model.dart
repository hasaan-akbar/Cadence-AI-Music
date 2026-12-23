import 'assistant_message_model.dart';
import 'mood_activity_profiles.dart';

/// Canonical Phase 7.3 Discovery Category identifiers.
abstract final class RecommendationCategoryId {
  static const String recommendedForYou = 'recommended_for_you';
  static const String becauseYouListenedTo = 'because_you_listened_to';
  static const String discoverNewArtists = 'discover_new_artists';
  static const String similarToYourFavorites = 'similar_to_your_favorites';
  static const String yourMusicMix = 'your_music_mix';
  static const String trendingForYou = 'trending_for_you';

  static const List<String> all = <String>[
    recommendedForYou,
    becauseYouListenedTo,
    discoverNewArtists,
    similarToYourFavorites,
    yourMusicMix,
    trendingForYou,
  ];
}

/// A single catalog-grounded recommendation item with explainable ranking
/// metadata (Phase 7.1–7.3).
class AssistantRecommendationItem {
  const AssistantRecommendationItem({
    required this.track,
    required this.score,
    required this.reason,
    this.matchedSignals = const <String>[],
    this.isFamiliar = false,
  });

  final AssistantTrackRecord track;
  final double score;
  final String reason;
  final List<String> matchedSignals;
  final bool isFamiliar;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'track': track.toJson(),
      'score': double.parse(score.toStringAsFixed(3)),
      'reason': reason,
      'matchedSignals': matchedSignals,
      'isFamiliar': isFamiliar,
    };
  }
}

/// Structured paginated output returned by [AiRecommendationService] for
/// conversational grounding, dedicated recommendations, and similar-track queries.
class AssistantRecommendationResult {
  const AssistantRecommendationResult({
    this.items = const <AssistantRecommendationItem>[],
    this.strategy = 'catalog_grounded',
    this.personalizationApplied = false,
    this.isFallback = false,
    this.extractedKeywords = const <String>[],
    this.targetBpmMin,
    this.targetBpmMax,
    this.languageFilter,
    this.totalCount,
    this.page = 1,
    this.limit = 6,
    this.hasMore = false,
    this.seedTrack,
  });

  final List<AssistantRecommendationItem> items;
  final String strategy;
  final bool personalizationApplied;
  final bool isFallback;
  final List<String> extractedKeywords;
  final int? targetBpmMin;
  final int? targetBpmMax;
  final String? languageFilter;
  final int? totalCount;
  final int page;
  final int limit;
  final bool hasMore;
  final AssistantTrackRecord? seedTrack;

  List<AssistantTrackRecord> get tracks =>
      items.map((item) => item.track).toList(growable: false);

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'items': items.map((i) => i.toJson()).toList(growable: false),
      'totalCount': totalCount ?? items.length,
      'page': page,
      'limit': limit,
      'hasMore': hasMore,
      'strategy': strategy,
      'personalizationApplied': personalizationApplied,
      'isFallback': isFallback,
      'extractedKeywords': extractedKeywords,
      if (targetBpmMin != null) 'targetBpmMin': targetBpmMin,
      if (targetBpmMax != null) 'targetBpmMax': targetBpmMax,
      if (languageFilter != null) 'languageFilter': languageFilter,
      if (seedTrack != null) 'seedTrack': seedTrack!.toJson(),
    };
  }
}

/// A single Discovery Category shelf returned by
/// `GET /api/v1/assistant/recommendations/feed` (Phase 7.3).
class RecommendationCategorySection {
  const RecommendationCategorySection({
    required this.id,
    required this.title,
    required this.subtitle,
    this.items = const <AssistantRecommendationItem>[],
    this.totalCount = 0,
    this.page = 1,
    this.limit = 6,
    this.hasMore = false,
    this.isFallback = false,
    this.strategy = 'catalog_grounded',
  });

  final String id;
  final String title;
  final String subtitle;
  final List<AssistantRecommendationItem> items;
  final int totalCount;
  final int page;
  final int limit;
  final bool hasMore;
  final bool isFallback;
  final String strategy;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'items': items.map((i) => i.toJson()).toList(growable: false),
      'totalCount': totalCount,
      'page': page,
      'limit': limit,
      'hasMore': hasMore,
      'isFallback': isFallback,
      'strategy': strategy,
    };
  }
}

/// Complete multi-category recommendation feed response payload.
class RecommendationFeedResult {
  const RecommendationFeedResult({
    required this.sections,
    required this.personalizationApplied,
    required this.isFallback,
    required this.generatedAt,
  });

  final List<RecommendationCategorySection> sections;
  final bool personalizationApplied;
  final bool isFallback;
  final DateTime generatedAt;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      'sections': sections.map((s) => s.toJson()).toList(growable: false),
      'sectionCount': sections.length,
      'personalizationApplied': personalizationApplied,
      'isFallback': isFallback,
      'generatedAt': generatedAt.toUtc().toIso8601String(),
    };
  }
}

/// Structured response payload for Phase 7.4 Mood & Activity Music Discovery
/// (`GET /api/v1/assistant/recommendations/mood-activity`).
class MoodActivityDiscoveryResult {
  const MoodActivityDiscoveryResult({
    this.selectedMood,
    this.selectedActivity,
    required this.collectionTitle,
    required this.collectionSubtitle,
    this.suggestedGenres = const <String>[],
    this.targetBpmMin,
    this.targetBpmMax,
    this.items = const <AssistantRecommendationItem>[],
    this.totalCount = 0,
    this.page = 1,
    this.limit = 10,
    this.hasMore = false,
    this.personalizationApplied = false,
    this.isFallback = false,
    this.emptyMessage,
  });

  final MoodActivityProfile? selectedMood;
  final MoodActivityProfile? selectedActivity;
  final String collectionTitle;
  final String collectionSubtitle;
  final List<String> suggestedGenres;
  final int? targetBpmMin;
  final int? targetBpmMax;
  final List<AssistantRecommendationItem> items;
  final int totalCount;
  final int page;
  final int limit;
  final bool hasMore;
  final bool personalizationApplied;
  final bool isFallback;
  final String? emptyMessage;

  Map<String, Object?> toJson() {
    return <String, Object?>{
      if (selectedMood != null) 'selectedMood': selectedMood!.toJson(),
      if (selectedActivity != null)
        'selectedActivity': selectedActivity!.toJson(),
      'collectionTitle': collectionTitle,
      'collectionSubtitle': collectionSubtitle,
      'suggestedGenres': suggestedGenres,
      if (targetBpmMin != null) 'targetBpmMin': targetBpmMin,
      if (targetBpmMax != null) 'targetBpmMax': targetBpmMax,
      'items': items.map((i) => i.toJson()).toList(growable: false),
      'totalCount': totalCount,
      'page': page,
      'limit': limit,
      'hasMore': hasMore,
      'personalizationApplied': personalizationApplied,
      'isFallback': isFallback,
      if (emptyMessage != null) 'emptyMessage': emptyMessage,
    };
  }
}
