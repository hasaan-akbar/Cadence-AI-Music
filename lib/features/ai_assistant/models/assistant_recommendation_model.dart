import 'assistant_response_model.dart';

/// A single explainable, catalog-grounded track recommendation returned by
/// `/api/v1/assistant/recommendations*` (Phase 7.1–7.3).
class AssistantRecommendationItem {
  const AssistantRecommendationItem({
    required this.track,
    required this.score,
    required this.reason,
    this.matchedSignals = const <String>[],
    this.isFamiliar = false,
  });

  final AssistantRecommendedTrack track;
  final double score;
  final String reason;
  final List<String> matchedSignals;
  final bool isFamiliar;

  factory AssistantRecommendationItem.fromMap(Map<String, dynamic> map) {
    final rawTrack = map['track'];
    final rawSignals = map['matchedSignals'];
    return AssistantRecommendationItem(
      track: rawTrack is Map
          ? AssistantRecommendedTrack.fromMap(
              Map<String, dynamic>.from(rawTrack),
            )
          : const AssistantRecommendedTrack(
              id: '',
              title: '',
              artistId: '',
              artistName: 'Unknown Artist',
            ),
      score: (map['score'] as num?)?.toDouble() ?? 0.0,
      reason: (map['reason'] as String?) ?? 'Matched from Cadence catalogue',
      matchedSignals: rawSignals is List
          ? rawSignals.whereType<String>().toList(growable: false)
          : const <String>[],
      isFamiliar: (map['isFamiliar'] as bool?) ?? false,
    );
  }
}

/// Paginated response payload returned by `POST /api/v1/assistant/recommendations`
/// and `GET /api/v1/assistant/recommendations/similar/<trackId>`.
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
    this.totalCount = 0,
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
  final int totalCount;
  final int page;
  final int limit;
  final bool hasMore;
  final AssistantRecommendedTrack? seedTrack;

  factory AssistantRecommendationResult.fromMap(Map<String, dynamic> map) {
    final rawItems = map['items'];
    final rawKeywords = map['extractedKeywords'];
    final rawSeed = map['seedTrack'];
    final parsedItems = rawItems is List
        ? rawItems
              .whereType<Map>()
              .map(
                (item) => AssistantRecommendationItem.fromMap(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <AssistantRecommendationItem>[];
    return AssistantRecommendationResult(
      items: parsedItems,
      strategy: (map['strategy'] as String?) ?? 'catalog_grounded',
      personalizationApplied: (map['personalizationApplied'] as bool?) ?? false,
      isFallback: (map['isFallback'] as bool?) ?? false,
      extractedKeywords: rawKeywords is List
          ? rawKeywords.whereType<String>().toList(growable: false)
          : const <String>[],
      targetBpmMin: (map['targetBpmMin'] as num?)?.toInt(),
      targetBpmMax: (map['targetBpmMax'] as num?)?.toInt(),
      languageFilter: map['languageFilter'] as String?,
      totalCount: (map['totalCount'] as num?)?.toInt() ?? parsedItems.length,
      page: (map['page'] as num?)?.toInt() ?? 1,
      limit: (map['limit'] as num?)?.toInt() ?? 6,
      hasMore: (map['hasMore'] as bool?) ?? false,
      seedTrack: rawSeed is Map
          ? AssistantRecommendedTrack.fromMap(
              Map<String, dynamic>.from(rawSeed),
            )
          : null,
    );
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

  factory RecommendationCategorySection.fromMap(Map<String, dynamic> map) {
    final rawItems = map['items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map>()
              .map(
                (item) => AssistantRecommendationItem.fromMap(
                  Map<String, dynamic>.from(item),
                ),
              )
              .toList(growable: false)
        : const <AssistantRecommendationItem>[];
    return RecommendationCategorySection(
      id: (map['id'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Recommended',
      subtitle: (map['subtitle'] as String?) ?? '',
      items: items,
      totalCount: (map['totalCount'] as num?)?.toInt() ?? items.length,
      page: (map['page'] as num?)?.toInt() ?? 1,
      limit: (map['limit'] as num?)?.toInt() ?? 6,
      hasMore: (map['hasMore'] as bool?) ?? false,
      isFallback: (map['isFallback'] as bool?) ?? false,
      strategy: (map['strategy'] as String?) ?? 'catalog_grounded',
    );
  }
}

/// Complete multi-category recommendation feed payload (Phase 7.3).
class RecommendationFeedPayload {
  const RecommendationFeedPayload({
    this.sections = const <RecommendationCategorySection>[],
    this.personalizationApplied = false,
    this.isFallback = false,
    this.generatedAt,
  });

  final List<RecommendationCategorySection> sections;
  final bool personalizationApplied;
  final bool isFallback;
  final DateTime? generatedAt;

  factory RecommendationFeedPayload.fromMap(Map<String, dynamic> map) {
    final rawSections = map['sections'];
    return RecommendationFeedPayload(
      sections: rawSections is List
          ? rawSections
                .whereType<Map>()
                .map(
                  (item) => RecommendationCategorySection.fromMap(
                    Map<String, dynamic>.from(item),
                  ),
                )
                .toList(growable: false)
          : const <RecommendationCategorySection>[],
      personalizationApplied: (map['personalizationApplied'] as bool?) ?? false,
      isFallback: (map['isFallback'] as bool?) ?? false,
      generatedAt: DateTime.tryParse((map['generatedAt'] as String?) ?? '')
          ?.toLocal(),
    );
  }
}
