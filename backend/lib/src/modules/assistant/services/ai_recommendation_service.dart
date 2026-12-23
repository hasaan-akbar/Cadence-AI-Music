import '../../../config/app_config.dart';
import '../dto/assistant_recommendation_dto.dart';
import '../dto/send_assistant_message_dto.dart';
import '../models/assistant_message_model.dart';
import '../models/assistant_recommendation_model.dart';
import '../models/mood_activity_profiles.dart';
import '../models/user_preference_context_model.dart';
import '../repositories/assistant_conversation_repository.dart';
import '../repositories/assistant_repository.dart';

/// Structured query signals extracted from a natural-language prompt, active
/// playback context, and optional user preferences.
class RecommendationQueryHints {
  const RecommendationQueryHints({
    this.keywords = const <String>[],
    this.minBpm,
    this.maxBpm,
    this.language,
    this.preferNewArtists = false,
    this.likeFavorites = false,
  });

  final List<String> keywords;
  final int? minBpm;
  final int? maxBpm;
  final String? language;
  final bool preferNewArtists;
  final bool likeFavorites;
}

/// Modular AI-Powered Music Recommendation Engine (Phase 7.1–7.3).
///
/// Guarantees:
/// - Every recommended track is retrieved from canonical MongoDB `tracks`
///   via [AssistantRepository.searchCatalogTracks] (zero fabrication).
/// - Unavailable tracks (missing `trackId`, `title`, or valid `audioUrl`) are
///   strictly filtered out.
/// - Deduplicates by `trackId` and enforces artist diversity caps to prevent
///   excessive repetition.
/// - Balances familiar anchors with new discovery tracks, penalizes skipped
///   tracks, and gracefully falls back for users with insufficient history.
/// - Completely independent of UI layers; supports pagination and optional
///   MongoDB snapshot persistence.
class AiRecommendationService {
  AiRecommendationService({
    required this.repository,
    this.snapshotRepository,
    this.config = const AiProviderConfig(),
    DateTime Function()? clock,
  }) : _clock = clock ?? (() => DateTime.now().toUtc());

  final AssistantRepository repository;
  final RecommendationSnapshotRepository? snapshotRepository;
  final AiProviderConfig config;
  final DateTime Function() _clock;

  static const Set<String> _stopWords = <String>{
    'the',
    'and',
    'for',
    'with',
    'into',
    'from',
    'that',
    'this',
    'some',
    'make',
    'create',
    'build',
    'give',
    'find',
    'show',
    'play',
    'playlist',
    'tracks',
    'track',
    'songs',
    'song',
    'music',
    'next',
    'minutes',
    'minute',
    'please',
    'about',
    'what',
    'more',
    'like',
    'something',
    'recommend',
    'suggest',
    'new',
    'artists',
    'artist',
    'favorites',
    'favourites',
  };

  /// Extracts search keywords, BPM bounds, regional/language filters, and
  /// discovery intents from [prompt], [playbackContext], and [preferenceContext].
  RecommendationQueryHints extractQueryHints(
    String prompt, {
    AssistantPlaybackContextDto? playbackContext,
    UserPreferenceContext? preferenceContext,
  }) {
    final lower = prompt.toLowerCase();
    int? minBpm;
    int? maxBpm;

    final detectedProfile = MoodActivityProfiles.detectFromPrompt(prompt);

    final bpmMatch = RegExp(r'(\d{2,3})\s*bpm').firstMatch(lower);
    if (bpmMatch != null) {
      final target = int.tryParse(bpmMatch.group(1)!);
      if (target != null && target >= 40 && target <= 240) {
        minBpm = (target - 18).clamp(40, 240);
        maxBpm = (target + 18).clamp(40, 240);
      }
    } else if (detectedProfile.mood != null ||
        detectedProfile.activity != null) {
      final moodP = detectedProfile.mood;
      final actP = detectedProfile.activity;
      if (moodP != null && actP != null) {
        minBpm = ((moodP.minBpm + actP.minBpm) / 2).round();
        maxBpm = ((moodP.maxBpm + actP.maxBpm) / 2).round();
      } else {
        final single = moodP ?? actP!;
        minBpm = single.minBpm;
        maxBpm = single.maxBpm;
      }
    } else if (lower.contains('workout') ||
        lower.contains('energetic') ||
        lower.contains('upbeat') ||
        lower.contains('gym') ||
        lower.contains('party')) {
      minBpm = 115;
    } else if (lower.contains('sleep') ||
        lower.contains('calm') ||
        lower.contains('relax') ||
        lower.contains('slow')) {
      maxBpm = 105;
    }

    String? language;
    if (lower.contains('urdu') || lower.contains('pakistani')) {
      language = 'ur';
    } else if (lower.contains('hindi') || lower.contains('indian')) {
      language = 'hi';
    } else if (lower.contains('punjabi')) {
      language = 'pa';
    } else if (lower.contains('pashto')) {
      language = 'ps';
    }

    final preferNewArtists =
        (lower.contains('new') &&
            (lower.contains('artist') || lower.contains('discover'))) ||
        lower.contains('fresh artists');
    final likeFavorites =
        lower.contains('like my favorite') ||
        lower.contains('like my favourite') ||
        lower.contains('similar to my favorite') ||
        lower.contains('similar to my favourite') ||
        lower.contains('like my liked');

    final rawTokens = lower
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length >= 3 && !_stopWords.contains(t))
        .toList();

    final keywords = <String>[];
    for (final token in rawTokens) {
      if (!keywords.contains(token)) {
        keywords.add(token);
      }
      if (keywords.length >= 5) break;
    }

    // Enrich keywords with canonical mood/activity genres when natural mood or
    // activity cues are expressed (e.g., "I feel stressed today").
    final detectedGenres = <String>[
      if (detectedProfile.mood != null)
        ...detectedProfile.mood!.suggestedGenres,
      if (detectedProfile.activity != null)
        ...detectedProfile.activity!.suggestedGenres,
    ];
    for (final genre in detectedGenres) {
      if (!keywords.any((k) => k.toLowerCase() == genre.toLowerCase())) {
        keywords.add(genre);
      }
      if (keywords.length >= 6) break;
    }

    // If user asks for "similar" songs and has active playback context, seed
    // search keywords with the currently playing artist/title.
    if ((lower.contains('similar') || lower.contains('like this')) &&
        !likeFavorites &&
        playbackContext != null) {
      if (playbackContext.activeArtistName != null &&
          playbackContext.activeArtistName!.trim().isNotEmpty) {
        keywords.insert(0, playbackContext.activeArtistName!.trim());
      } else if (playbackContext.activeTrackTitle != null &&
          playbackContext.activeTrackTitle!.trim().isNotEmpty) {
        keywords.insert(0, playbackContext.activeTrackTitle!.trim());
      }
    }

    // When no explicit prompt keywords exist and personalization is allowed,
    // fall back to user's favorite genres to keep discovery relevant.
    if ((keywords.isEmpty || likeFavorites) &&
        preferenceContext != null &&
        preferenceContext.canPersonalize &&
        config.personalizationEnabled) {
      for (final genre in preferenceContext.effectiveGenres.take(3)) {
        if (!keywords.any((k) => k.toLowerCase() == genre.toLowerCase())) {
          keywords.add(genre);
        }
      }
    }

    return RecommendationQueryHints(
      keywords: List<String>.unmodifiable(keywords),
      minBpm: minBpm,
      maxBpm: maxBpm,
      language: language,
      preferNewArtists: preferNewArtists,
      likeFavorites: likeFavorites,
    );
  }

  /// Retrieves and ranks catalog candidates to ground a conversational AI turn.
  Future<AssistantRecommendationResult> recommendForPrompt({
    required String prompt,
    AssistantPlaybackContextDto? playbackContext,
    UserPreferenceContext? preferenceContext,
    int? limit,
  }) async {
    final safeLimit = (limit ?? config.recommendationLimit).clamp(1, 20);
    final hints = extractQueryHints(
      prompt,
      playbackContext: playbackContext,
      preferenceContext: preferenceContext,
    );

    final fetchCount = (safeLimit * 3).clamp(safeLimit, 36);
    final candidates = await repository.searchCatalogTracks(
      keywords: hints.keywords,
      minBpm: hints.minBpm,
      maxBpm: hints.maxBpm,
      language: hints.language,
      limit: fetchCount,
    );

    final excludeTrackIds = <String>{
      if (hints.likeFavorites && preferenceContext != null)
        ...preferenceContext.likedTrackIds,
      if (playbackContext?.activeTrackId != null &&
          (prompt.toLowerCase().contains('similar') ||
              prompt.toLowerCase().contains('like this')))
        playbackContext!.activeTrackId!,
    };

    var result = _rankCandidates(
      candidates: candidates,
      keywords: hints.keywords,
      minBpm: hints.minBpm,
      maxBpm: hints.maxBpm,
      languageFilter: hints.language,
      playbackContext: playbackContext,
      preferenceContext: preferenceContext,
      limit: safeLimit,
      page: 1,
      excludeTrackIds: excludeTrackIds,
      excludeKnownArtists: hints.preferNewArtists,
      balanceFamiliarity: !hints.likeFavorites && !hints.preferNewArtists,
    );

    // If strict artist/keyword filtering + excluding the active/liked track
    // left zero candidates, broaden to general catalog while keeping exclusions.
    if (result.items.isEmpty &&
        (excludeTrackIds.isNotEmpty || hints.preferNewArtists)) {
      final broader = await repository.searchCatalogTracks(
        keywords:
            (preferenceContext != null && preferenceContext.canPersonalize)
            ? preferenceContext.effectiveGenres
            : const <String>[],
        language: hints.language,
        limit: fetchCount,
      );
      result = _rankCandidates(
        candidates: broader,
        keywords: hints.keywords,
        minBpm: hints.minBpm,
        maxBpm: hints.maxBpm,
        languageFilter: hints.language,
        playbackContext: playbackContext,
        preferenceContext: preferenceContext,
        limit: safeLimit,
        page: 1,
        excludeTrackIds: excludeTrackIds,
        excludeKnownArtists: hints.preferNewArtists,
        balanceFamiliarity: false,
      );
    }

    return result;
  }

  /// Dedicated paginated personalized recommendations endpoint
  /// (`POST /api/v1/assistant/recommendations`).
  Future<AssistantRecommendationResult> getPersonalizedRecommendations({
    required AssistantRecommendationRequestDto dto,
    UserPreferenceContext? preferenceContext,
  }) async {
    final safeLimit = dto.limit.clamp(1, 20);
    final safePage = dto.page.clamp(1, 50);
    final seed = <String>[
      if (dto.seedPrompt != null) dto.seedPrompt!,
      if (dto.mood != null) dto.mood!,
      ...dto.genres,
    ].join(' ');

    final hints = extractQueryHints(
      seed,
      playbackContext: dto.context,
      preferenceContext: preferenceContext,
    );

    final mergedKeywords = <String>[...dto.genres, ...hints.keywords];
    final dedupedKeywords = <String>[];
    for (final keyword in mergedKeywords) {
      final clean = keyword.trim();
      if (clean.isEmpty) continue;
      if (!dedupedKeywords.any((k) => k.toLowerCase() == clean.toLowerCase())) {
        dedupedKeywords.add(clean);
      }
      if (dedupedKeywords.length >= 6) break;
    }

    final effectiveMinBpm = dto.minBpm ?? hints.minBpm;
    final effectiveMaxBpm = dto.maxBpm ?? hints.maxBpm;
    final effectiveLanguage = dto.language ?? hints.language;

    final fetchCount = (safePage * safeLimit * 2).clamp(24, 80);
    final candidates = await repository.searchCatalogTracks(
      keywords: dedupedKeywords,
      minBpm: effectiveMinBpm,
      maxBpm: effectiveMaxBpm,
      language: effectiveLanguage,
      limit: fetchCount,
    );

    return _rankCandidates(
      candidates: candidates,
      keywords: dedupedKeywords,
      minBpm: effectiveMinBpm,
      maxBpm: effectiveMaxBpm,
      languageFilter: effectiveLanguage,
      playbackContext: dto.context,
      preferenceContext: preferenceContext,
      limit: safeLimit,
      page: safePage,
      excludeKnownArtists: hints.preferNewArtists,
      balanceFamiliarity: false,
    );
  }

  /// Generates all 6 Phase 7.3 Discovery Categories (or a single requested
  /// category) from a single catalog pass to avoid unnecessary database queries.
  Future<RecommendationFeedResult> getDiscoveryFeed({
    required String userId,
    UserPreferenceContext? preferenceContext,
    String? category,
    int limit = 6,
    int page = 1,
  }) async {
    final safeLimit = limit.clamp(1, 20);
    final safePage = page.clamp(1, 50);
    final poolLimit = (safePage * safeLimit * 3).clamp(36, 100);

    // Single catalog query shared across all category builders.
    final rawPool = await repository.searchCatalogTracks(limit: poolLimit);
    final playablePool = _filterPlayableAndDeduplicate(rawPool);

    final canPersonalize =
        config.personalizationEnabled &&
        (preferenceContext?.hasSufficientSignals ?? false);
    final targetCategories = (category != null && category.trim().isNotEmpty)
        ? <String>[category.trim()]
        : RecommendationCategoryId.all;

    final sections = <RecommendationCategorySection>[];
    for (final catId in targetCategories) {
      final section = _buildCategorySection(
        categoryId: catId,
        pool: playablePool,
        preferenceContext: preferenceContext,
        canPersonalize: canPersonalize,
        limit: safeLimit,
        page: safePage,
      );
      sections.add(section);
    }

    final now = _clock();
    if (snapshotRepository != null && sections.isNotEmpty) {
      final primary = sections.first;
      try {
        await snapshotRepository!.saveSnapshot(
          userId: userId,
          category: primary.id,
          trackIds: primary.items
              .map((i) => i.track.trackId)
              .toList(growable: false),
          strategy: primary.strategy,
          generatedAt: now,
        );
      } catch (_) {
        // Non-fatal persistence safeguard: never fail recommendation delivery.
      }
    }

    return RecommendationFeedResult(
      sections: List<RecommendationCategorySection>.unmodifiable(sections),
      personalizationApplied: canPersonalize,
      isFallback: !canPersonalize,
      generatedAt: now,
    );
  }

  /// Computes similar tracks for [seedTrackId] based on artist, shared genres,
  /// BPM proximity, language match, and user listening patterns (Phase 7.3).
  Future<AssistantRecommendationResult> getSimilarTracks({
    required String seedTrackId,
    UserPreferenceContext? preferenceContext,
    int limit = 6,
    int page = 1,
  }) async {
    final safeLimit = limit.clamp(1, 20);
    final safePage = page.clamp(1, 50);
    final rawPool = await repository.searchCatalogTracks(limit: 80);
    final playablePool = _filterPlayableAndDeduplicate(rawPool);

    AssistantTrackRecord? seed;
    for (final track in rawPool) {
      if (track.trackId == seedTrackId.trim()) {
        seed = track;
        break;
      }
    }

    if (seed == null) {
      return AssistantRecommendationResult(
        items: const <AssistantRecommendationItem>[],
        strategy: 'seed_not_found',
        personalizationApplied: false,
        isFallback: true,
        totalCount: 0,
        page: safePage,
        limit: safeLimit,
        hasMore: false,
      );
    }

    final seedGenresLower = seed.genres.map((g) => g.toLowerCase()).toSet();
    final canPersonalize =
        config.personalizationEnabled &&
        (preferenceContext?.canPersonalize ?? false);
    final skippedIds = canPersonalize
        ? preferenceContext!.skippedTrackIds.toSet()
        : const <String>{};
    final familiarIds = canPersonalize
        ? preferenceContext!.familiarTrackIds
        : const <String>{};

    final scored = <AssistantRecommendationItem>[];
    for (final candidate in playablePool) {
      if (candidate.trackId == seed.trackId) continue;

      var score = 0.5;
      final signals = <String>[];

      // 1. Artist match
      if ((seed.artistId.isNotEmpty && candidate.artistId == seed.artistId) ||
          candidate.artistName.toLowerCase() == seed.artistName.toLowerCase()) {
        score += 0.7;
        signals.add('same_artist');
      }

      // 2. Shared genre overlap
      final sharedGenres = candidate.genres
          .where((g) => seedGenresLower.contains(g.toLowerCase()))
          .length;
      if (sharedGenres > 0) {
        score += sharedGenres * 0.55;
        signals.add('similar_genre');
      }

      // 3. BPM / audio characteristic proximity
      if (seed.bpm != null && candidate.bpm != null) {
        final bpmDiff = (seed.bpm! - candidate.bpm!).abs();
        if (bpmDiff <= 15) {
          score += 0.45;
          signals.add('tempo_match');
        } else if (bpmDiff <= 30) {
          score += 0.2;
          signals.add('tempo_compatible');
        }
      }

      // 4. Language compatibility
      if (seed.language.isNotEmpty &&
          candidate.language.toLowerCase() == seed.language.toLowerCase()) {
        score += 0.25;
        signals.add('same_language');
      }

      // 5. Penalize skipped tracks
      if (skippedIds.contains(candidate.trackId)) {
        score -= 0.75;
      }

      scored.add(
        AssistantRecommendationItem(
          track: candidate,
          score: score,
          reason: _buildSimilarReason(seed, signals),
          matchedSignals: List<String>.unmodifiable(signals),
          isFamiliar: familiarIds.contains(candidate.trackId),
        ),
      );
    }

    scored.sort((a, b) => b.score.compareTo(a.score));
    final diversified = _applyArtistDiversityCap(scored, maxPerArtist: 2);
    final paginated = _paginate(diversified, page: safePage, limit: safeLimit);

    return AssistantRecommendationResult(
      items: paginated.items,
      strategy: 'similar_metadata',
      personalizationApplied: canPersonalize,
      isFallback: false,
      totalCount: diversified.length,
      page: safePage,
      limit: safeLimit,
      hasMore: paginated.hasMore,
      seedTrack: seed,
    );
  }

  /// Generates a personalized, catalog-grounded music collection for a
  /// user-selected [mood] and/or [activity] (Phase 7.4).
  ///
  /// Strictly filters out unavailable tracks and returns an honest empty state
  /// when no playable tracks exist in the catalog.
  Future<MoodActivityDiscoveryResult> discoverByMoodOrActivity({
    MoodActivityProfile? mood,
    MoodActivityProfile? activity,
    UserPreferenceContext? preferenceContext,
    int limit = 10,
    int page = 1,
  }) async {
    final safeLimit = limit.clamp(1, 20);
    final safePage = page.clamp(1, 50);

    final suggestedGenres = <String>[];
    for (final genre in <String>[
      if (mood != null) ...mood.suggestedGenres,
      if (activity != null) ...activity.suggestedGenres,
    ]) {
      if (!suggestedGenres.any((g) => g.toLowerCase() == genre.toLowerCase())) {
        suggestedGenres.add(genre);
      }
    }

    final int? targetMinBpm;
    final int? targetMaxBpm;
    if (mood != null && activity != null) {
      targetMinBpm = ((mood.minBpm + activity.minBpm) / 2).round();
      targetMaxBpm = ((mood.maxBpm + activity.maxBpm) / 2).round();
    } else {
      final active = mood ?? activity;
      targetMinBpm = active?.minBpm;
      targetMaxBpm = active?.maxBpm;
    }

    final String collectionTitle;
    final String collectionSubtitle;
    if (mood != null && activity != null) {
      collectionTitle = '${mood.label} ${activity.label} Mix';
      collectionSubtitle =
          '${mood.description} Tailored for ${activity.label.toLowerCase()}.';
    } else if (mood != null) {
      collectionTitle = mood.collectionTitle;
      collectionSubtitle = mood.description;
    } else if (activity != null) {
      collectionTitle = activity.collectionTitle;
      collectionSubtitle = activity.description;
    } else {
      collectionTitle = 'Mood & Activity Mix';
      collectionSubtitle = 'Curated tracks from the Cadence catalogue.';
    }

    final fetchCount = (safePage * safeLimit * 3).clamp(30, 80);
    final candidates = await repository.searchCatalogTracks(
      keywords: suggestedGenres,
      minBpm: targetMinBpm,
      maxBpm: targetMaxBpm,
      limit: fetchCount,
    );

    final ranked = _rankCandidates(
      candidates: candidates,
      keywords: suggestedGenres,
      minBpm: targetMinBpm,
      maxBpm: targetMaxBpm,
      languageFilter: null,
      playbackContext: null,
      preferenceContext: preferenceContext,
      limit: safeLimit,
      page: safePage,
      balanceFamiliarity: true,
    );

    return MoodActivityDiscoveryResult(
      selectedMood: mood,
      selectedActivity: activity,
      collectionTitle: collectionTitle,
      collectionSubtitle: collectionSubtitle,
      suggestedGenres: List<String>.unmodifiable(suggestedGenres),
      targetBpmMin: targetMinBpm,
      targetBpmMax: targetMaxBpm,
      items: ranked.items,
      totalCount: ranked.totalCount ?? ranked.items.length,
      page: safePage,
      limit: safeLimit,
      hasMore: ranked.hasMore,
      personalizationApplied: ranked.personalizationApplied,
      isFallback: ranked.isFallback,
      emptyMessage: ranked.items.isEmpty
          ? 'No playable tracks are currently available for $collectionTitle. Try selecting another mood or activity.'
          : null,
    );
  }

  RecommendationCategorySection _buildCategorySection({
    required String categoryId,
    required List<AssistantTrackRecord> pool,
    required UserPreferenceContext? preferenceContext,
    required bool canPersonalize,
    required int limit,
    required int page,
  }) {
    switch (categoryId) {
      case RecommendationCategoryId.becauseYouListenedTo:
        final recentArtist =
            (canPersonalize && preferenceContext!.recentArtistNames.isNotEmpty)
            ? preferenceContext.recentArtistNames.first
            : null;
        final result = _rankCandidates(
          candidates: pool,
          keywords: recentArtist != null ? <String>[recentArtist] : const [],
          minBpm: null,
          maxBpm: null,
          languageFilter: null,
          playbackContext: null,
          preferenceContext: preferenceContext,
          limit: limit,
          page: page,
          balanceFamiliarity: false,
        );
        return RecommendationCategorySection(
          id: categoryId,
          title: 'Because You Listened To',
          subtitle: recentArtist != null
              ? 'Inspired by your recent listens to $recentArtist'
              : 'Explore curated highlights from the Cadence catalogue',
          items: result.items,
          totalCount: result.totalCount ?? result.items.length,
          page: page,
          limit: limit,
          hasMore: result.hasMore,
          isFallback: recentArtist == null || result.isFallback,
          strategy: recentArtist != null
              ? 'listening_history_seeded'
              : 'fallback_trending',
        );

      case RecommendationCategoryId.discoverNewArtists:
        final result = _rankCandidates(
          candidates: pool,
          keywords: canPersonalize
              ? preferenceContext!.effectiveGenres
              : const <String>[],
          minBpm: null,
          maxBpm: null,
          languageFilter: null,
          playbackContext: null,
          preferenceContext: preferenceContext,
          limit: limit,
          page: page,
          excludeKnownArtists: canPersonalize,
          maxPerArtist: 1,
          balanceFamiliarity: false,
        );
        return RecommendationCategorySection(
          id: categoryId,
          title: 'Discover New Artists',
          subtitle: canPersonalize
              ? 'Fresh artists aligned with your genres and tempo'
              : 'Notable artists across the Cadence catalogue',
          items: result.items,
          totalCount: result.totalCount ?? result.items.length,
          page: page,
          limit: limit,
          hasMore: result.hasMore,
          isFallback: result.isFallback,
          strategy: canPersonalize
              ? 'new_artist_discovery'
              : 'fallback_trending',
        );

      case RecommendationCategoryId.similarToYourFavorites:
        final likedIds = canPersonalize
            ? preferenceContext!.likedTrackIds.toSet()
            : const <String>{};
        final favoriteGenres = _deriveGenresFromTrackIds(pool, likedIds);
        final mergedGenres = <String>[
          ...favoriteGenres,
          if (canPersonalize) ...preferenceContext!.effectiveGenres,
        ];
        final result = _rankCandidates(
          candidates: pool,
          keywords: mergedGenres,
          minBpm: null,
          maxBpm: null,
          languageFilter: null,
          playbackContext: null,
          preferenceContext: preferenceContext,
          limit: limit,
          page: page,
          excludeTrackIds: likedIds,
          balanceFamiliarity: false,
        );
        return RecommendationCategorySection(
          id: categoryId,
          title: 'Similar To Your Favorites',
          subtitle: likedIds.isNotEmpty
              ? 'Tracks sharing sound and genres with your liked songs'
              : 'Popular tracks to help kick-start your favorites',
          items: result.items,
          totalCount: result.totalCount ?? result.items.length,
          page: page,
          limit: limit,
          hasMore: result.hasMore,
          isFallback: likedIds.isEmpty || result.isFallback,
          strategy: likedIds.isNotEmpty
              ? 'favorites_similarity'
              : 'fallback_trending',
        );

      case RecommendationCategoryId.yourMusicMix:
        final result = _rankCandidates(
          candidates: pool,
          keywords: canPersonalize
              ? preferenceContext!.effectiveGenres
              : const <String>[],
          minBpm: null,
          maxBpm: null,
          languageFilter: null,
          playbackContext: null,
          preferenceContext: preferenceContext,
          limit: limit,
          page: page,
          balanceFamiliarity: true,
          familiarShareRatio: 0.45,
        );
        return RecommendationCategorySection(
          id: categoryId,
          title: 'Your Music Mix',
          subtitle: canPersonalize
              ? 'A balanced blend of familiar favorites and new discoveries'
              : 'A diverse listening mix from the Cadence catalogue',
          items: result.items,
          totalCount: result.totalCount ?? result.items.length,
          page: page,
          limit: limit,
          hasMore: result.hasMore,
          isFallback: result.isFallback,
          strategy: canPersonalize ? 'balanced_mix' : 'fallback_trending',
        );

      case RecommendationCategoryId.trendingForYou:
        final result = _rankCandidates(
          candidates: pool,
          keywords: canPersonalize
              ? preferenceContext!.effectiveGenres
              : const <String>[],
          minBpm: null,
          maxBpm: null,
          languageFilter: null,
          playbackContext: null,
          preferenceContext: preferenceContext,
          limit: limit,
          page: page,
          balanceFamiliarity: false,
        );
        return RecommendationCategorySection(
          id: categoryId,
          title: 'Trending Based On Your Preferences',
          subtitle: canPersonalize
              ? 'Trending catalogue picks tuned to your preferred genres'
              : 'Trending tracks across Cadence AI',
          items: result.items,
          totalCount: result.totalCount ?? result.items.length,
          page: page,
          limit: limit,
          hasMore: result.hasMore,
          isFallback: result.isFallback,
          strategy: canPersonalize
              ? 'personalized_trending'
              : 'fallback_trending',
        );

      case RecommendationCategoryId.recommendedForYou:
      default:
        final result = _rankCandidates(
          candidates: pool,
          keywords: canPersonalize
              ? preferenceContext!.effectiveGenres
              : const <String>[],
          minBpm: null,
          maxBpm: null,
          languageFilter: null,
          playbackContext: null,
          preferenceContext: preferenceContext,
          limit: limit,
          page: page,
          balanceFamiliarity: true,
        );
        return RecommendationCategorySection(
          id: RecommendationCategoryId.recommendedForYou,
          title: 'Recommended For You',
          subtitle: canPersonalize
              ? 'Personalized from your favorites, playlists, and listening history'
              : 'Curated fallback recommendations while you build your taste profile',
          items: result.items,
          totalCount: result.totalCount ?? result.items.length,
          page: page,
          limit: limit,
          hasMore: result.hasMore,
          isFallback: result.isFallback,
          strategy: result.strategy,
        );
    }
  }

  AssistantRecommendationResult _rankCandidates({
    required List<AssistantTrackRecord> candidates,
    required List<String> keywords,
    required int? minBpm,
    required int? maxBpm,
    required String? languageFilter,
    required AssistantPlaybackContextDto? playbackContext,
    required UserPreferenceContext? preferenceContext,
    required int limit,
    required int page,
    Set<String> excludeTrackIds = const <String>{},
    bool excludeKnownArtists = false,
    bool balanceFamiliarity = true,
    double familiarShareRatio = 0.35,
    int maxPerArtist = 2,
  }) {
    final playable = _filterPlayableAndDeduplicate(candidates);

    final canPersonalize =
        config.personalizationEnabled &&
        (preferenceContext?.canPersonalize ?? false);
    final hasHistory =
        canPersonalize && (preferenceContext?.hasSufficientSignals ?? false);

    final prefGenres = canPersonalize
        ? preferenceContext!.effectiveGenres.map((g) => g.toLowerCase()).toSet()
        : const <String>{};
    final recentArtists = canPersonalize
        ? preferenceContext!.recentArtistNames
              .map((a) => a.toLowerCase())
              .toSet()
        : const <String>{};
    final followedArtistIds = canPersonalize
        ? preferenceContext!.followedArtistIds.toSet()
        : const <String>{};
    final followedArtistNames = canPersonalize
        ? preferenceContext!.followedArtistNames
              .map((a) => a.toLowerCase())
              .toSet()
        : const <String>{};
    final likedIds = canPersonalize
        ? preferenceContext!.likedTrackIds.toSet()
        : const <String>{};
    final completedIds = canPersonalize
        ? preferenceContext!.completedTrackIds.toSet()
        : const <String>{};
    final skippedIds = canPersonalize
        ? preferenceContext!.skippedTrackIds.toSet()
        : const <String>{};
    final dislikedIds = canPersonalize
        ? preferenceContext!.dislikedTrackIds.toSet()
        : const <String>{};
    final artistAffinity = canPersonalize
        ? preferenceContext!.artistAffinityScores
        : const <String, double>{};
    final genreAffinity = canPersonalize
        ? preferenceContext!.genreAffinityScores
        : const <String, double>{};
    final playlistTrackIds = canPersonalize
        ? preferenceContext!.playlistTrackIds.toSet()
        : const <String>{};
    final familiarIds = canPersonalize
        ? preferenceContext!.familiarTrackIds
        : const <String>{};

    final preferredLang = canPersonalize
        ? preferenceContext!.preferredLanguage.toLowerCase()
        : null;
    final activeArtist = playbackContext?.activeArtistName?.toLowerCase();
    final activeTrackId = playbackContext?.activeTrackId;

    var anyPersonalizedBoost = false;
    final scored = <AssistantRecommendationItem>[];

    for (final track in playable) {
      if (excludeTrackIds.contains(track.trackId) ||
          dislikedIds.contains(track.trackId)) {
        continue;
      }

      final artistLower = track.artistName.toLowerCase();
      final isKnownArtist =
          followedArtistIds.contains(track.artistId) ||
          followedArtistNames.contains(artistLower) ||
          recentArtists.contains(artistLower);
      if (excludeKnownArtists && isKnownArtist) continue;

      var score = 1.0;
      final signals = <String>[];
      final haystack = <String>[
        track.title,
        track.artistName,
        track.albumTitle ?? '',
        ...track.genres,
      ].join(' ').toLowerCase();

      // 1. Prompt / keyword relevance
      var keywordHits = 0;
      for (final keyword in keywords) {
        if (haystack.contains(keyword.toLowerCase())) {
          keywordHits++;
        }
      }
      if (keywordHits > 0) {
        score += keywordHits * 0.45;
        signals.add('query_match');
      }

      // 2. BPM range alignment
      if ((minBpm != null || maxBpm != null) && track.bpm != null) {
        final inMin = minBpm == null || track.bpm! >= minBpm;
        final inMax = maxBpm == null || track.bpm! <= maxBpm;
        if (inMin && inMax) {
          score += 0.35;
          signals.add('bpm_match');
        }
      }

      // 3. Active playback context similarity
      if (activeTrackId != null && track.trackId == activeTrackId) {
        score -= 0.6;
      } else if (activeArtist != null &&
          activeArtist.isNotEmpty &&
          artistLower.contains(activeArtist)) {
        score += 0.3;
        signals.add('active_artist_context');
      }

      // 4. Privacy-gated user personalization signals (only when user has
      //    real preference or listening signals; cold-start stays fallback).
      if (hasHistory) {
        final trackGenresLower = track.genres.map((g) => g.toLowerCase());
        if (trackGenresLower.any(prefGenres.contains)) {
          score += 0.35;
          signals.add('favorite_genre');
          anyPersonalizedBoost = true;
        }
        if (preferredLang != null &&
            preferredLang.isNotEmpty &&
            track.language.toLowerCase() == preferredLang) {
          score += 0.2;
          signals.add('preferred_language');
          anyPersonalizedBoost = true;
        }
        if (followedArtistIds.contains(track.artistId) ||
            followedArtistNames.contains(artistLower)) {
          score += 0.35;
          signals.add('followed_artist');
          anyPersonalizedBoost = true;
        } else if (recentArtists.contains(artistLower)) {
          score += 0.25;
          signals.add('recent_artist_affinity');
          anyPersonalizedBoost = true;
        }
        if (likedIds.contains(track.trackId)) {
          score += 0.2;
          signals.add('liked_track_anchor');
          anyPersonalizedBoost = true;
        }
        if (playlistTrackIds.contains(track.trackId)) {
          score += 0.15;
          signals.add('playlist_anchor');
          anyPersonalizedBoost = true;
        }
        if (completedIds.contains(track.trackId)) {
          score += 0.15;
          signals.add('completed_listen');
          anyPersonalizedBoost = true;
        }
        if (skippedIds.contains(track.trackId)) {
          score -= 0.85;
          signals.add('recently_skipped_penalty');
        }
        // Adaptive artist affinity from listening intelligence engine
        final adaptiveArtistScore = artistAffinity[artistLower];
        if (adaptiveArtistScore != null && adaptiveArtistScore >= 2.0) {
          score += (adaptiveArtistScore * 0.12).clamp(0.15, 0.75);
          signals.add('frequently_played_artist');
          anyPersonalizedBoost = true;
        }
        // Adaptive genre affinity / repeated skip genre penalty
        for (final g in trackGenresLower) {
          final gScore = genreAffinity[g];
          if (gScore == null) continue;
          if (gScore >= 2.0) {
            score += (gScore * 0.08).clamp(0.1, 0.45);
            if (!signals.contains('adaptive_genre_affinity')) {
              signals.add('adaptive_genre_affinity');
            }
            anyPersonalizedBoost = true;
          } else if (gScore <= -2.0) {
            score -= 0.6;
            if (!signals.contains('repeated_skip_genre_penalty')) {
              signals.add('repeated_skip_genre_penalty');
            }
          }
        }
      }

      scored.add(
        AssistantRecommendationItem(
          track: track,
          score: score,
          reason: _buildReason(signals, isFallback: !hasHistory),
          matchedSignals: List<String>.unmodifiable(signals),
          isFamiliar: familiarIds.contains(track.trackId),
        ),
      );
    }

    scored.sort((a, b) => b.score.compareTo(a.score));

    final diversified = _applyArtistDiversityCap(
      scored,
      maxPerArtist: maxPerArtist,
    );
    final ordered = balanceFamiliarity
        ? _balanceFamiliarAndNew(
            diversified,
            familiarShareRatio: familiarShareRatio,
          )
        : diversified;

    final paginated = _paginate(ordered, page: page, limit: limit);
    final hasExplicitCriteria =
        keywords.isNotEmpty ||
        languageFilter != null ||
        minBpm != null ||
        maxBpm != null;
    final isFallback = !hasHistory && !hasExplicitCriteria;

    return AssistantRecommendationResult(
      items: paginated.items,
      strategy: anyPersonalizedBoost
          ? 'personalized_catalog'
          : (isFallback ? 'fallback_trending' : 'catalog_grounded'),
      personalizationApplied: anyPersonalizedBoost,
      isFallback: isFallback,
      extractedKeywords: keywords,
      targetBpmMin: minBpm,
      targetBpmMax: maxBpm,
      languageFilter: languageFilter,
      totalCount: ordered.length,
      page: page,
      limit: limit,
      hasMore: paginated.hasMore,
    );
  }

  /// Filters out unavailable tracks (missing ID, title, or valid audio URL)
  /// and removes duplicate `trackId` entries while preserving order.
  static List<AssistantTrackRecord> _filterPlayableAndDeduplicate(
    List<AssistantTrackRecord> tracks,
  ) {
    final seenIds = <String>{};
    final result = <AssistantTrackRecord>[];
    for (final track in tracks) {
      final id = track.trackId.trim();
      final title = track.title.trim();
      final url = track.audioUrl.trim();
      if (id.isEmpty || title.isEmpty || !_isValidAudioUrl(url)) continue;
      if (seenIds.add(id)) {
        result.add(track);
      }
    }
    return result;
  }

  static bool _isValidAudioUrl(String url) {
    if (url.isEmpty) return false;
    final uri = Uri.tryParse(url);
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  /// Limits tracks per artist to avoid excessive repetition in recommendations.
  static List<AssistantRecommendationItem> _applyArtistDiversityCap(
    List<AssistantRecommendationItem> items, {
    required int maxPerArtist,
  }) {
    final counts = <String, int>{};
    final capped = <AssistantRecommendationItem>[];
    for (final item in items) {
      final key = item.track.artistId.trim().isNotEmpty
          ? item.track.artistId.trim().toLowerCase()
          : item.track.artistName.trim().toLowerCase();
      final current = counts[key] ?? 0;
      if (current >= maxPerArtist) continue;
      counts[key] = current + 1;
      capped.add(item);
    }
    return capped;
  }

  /// Interleaves new discovery tracks with familiar anchors so the user gets
  /// fresh music without losing personal continuity.
  static List<AssistantRecommendationItem> _balanceFamiliarAndNew(
    List<AssistantRecommendationItem> items, {
    double familiarShareRatio = 0.35,
  }) {
    final familiar = items.where((i) => i.isFamiliar).toList();
    final novel = items.where((i) => !i.isFamiliar).toList();
    if (familiar.isEmpty || novel.isEmpty) return items;

    final balanced = <AssistantRecommendationItem>[];
    var fIdx = 0;
    var nIdx = 0;
    final novelStep = familiarShareRatio >= 0.45 ? 1 : 2;

    while (nIdx < novel.length || fIdx < familiar.length) {
      for (var i = 0; i < novelStep && nIdx < novel.length; i++) {
        balanced.add(novel[nIdx++]);
      }
      if (fIdx < familiar.length) {
        balanced.add(familiar[fIdx++]);
      }
    }
    return balanced;
  }

  static ({List<AssistantRecommendationItem> items, bool hasMore}) _paginate(
    List<AssistantRecommendationItem> items, {
    required int page,
    required int limit,
  }) {
    final start = (page - 1) * limit;
    if (start >= items.length) {
      return (items: const <AssistantRecommendationItem>[], hasMore: false);
    }
    final end = (start + limit).clamp(0, items.length);
    return (
      items: List<AssistantRecommendationItem>.unmodifiable(
        items.sublist(start, end),
      ),
      hasMore: end < items.length,
    );
  }

  static List<String> _deriveGenresFromTrackIds(
    List<AssistantTrackRecord> pool,
    Set<String> trackIds,
  ) {
    if (trackIds.isEmpty) return const <String>[];
    final genres = <String>[];
    for (final track in pool) {
      if (!trackIds.contains(track.trackId)) continue;
      for (final g in track.genres) {
        if (!genres.any((e) => e.toLowerCase() == g.toLowerCase())) {
          genres.add(g);
        }
      }
    }
    return genres;
  }

  static String _buildSimilarReason(
    AssistantTrackRecord seed,
    List<String> signals,
  ) {
    if (signals.contains('same_artist')) {
      return 'More from ${seed.artistName}';
    }
    if (signals.contains('similar_genre') && signals.contains('tempo_match')) {
      return 'Matches the genre and tempo of "${seed.title}"';
    }
    if (signals.contains('similar_genre')) {
      return 'Shares genres with "${seed.title}"';
    }
    if (signals.contains('tempo_match')) {
      return 'Similar tempo to "${seed.title}"';
    }
    return 'Recommended alongside "${seed.title}"';
  }

  static String _buildReason(List<String> signals, {required bool isFallback}) {
    if (signals.contains('favorite_genre') && signals.contains('query_match')) {
      return 'Matches your request and favorite genres';
    }
    if (signals.contains('followed_artist')) {
      return 'From an artist you follow';
    }
    if (signals.contains('active_artist_context')) {
      return 'Complements what you are currently listening to';
    }
    if (signals.contains('favorite_genre')) {
      return 'Aligned with your favorite genres';
    }
    if (signals.contains('recent_artist_affinity')) {
      return 'Based on artists you recently listened to';
    }
    if (signals.contains('playlist_anchor')) {
      return 'Inspired by your saved playlists';
    }
    if (signals.contains('bpm_match')) {
      return 'Matches your target tempo range';
    }
    if (signals.contains('query_match')) {
      return 'Matched from the Cadence catalogue';
    }
    if (isFallback) {
      return 'Popular in the Cadence catalogue';
    }
    return 'Selected from the Cadence catalogue';
  }
}
