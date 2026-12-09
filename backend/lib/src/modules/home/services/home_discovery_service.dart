import '../../../shared/exceptions/api_exception.dart';
import '../dto/record_play_dto.dart';
import '../models/home_feed_model.dart';
import '../repositories/home_discovery_repository.dart';

/// Business logic for composing personalized Home Discovery feeds, recording
/// listening history, and toggling liked tracks.
class HomeDiscoveryService {
  const HomeDiscoveryService(this._repository);

  final HomeDiscoveryRepository _repository;

  static const List<String> defaultCategories = <String>[
    'All',
    'AI Curated',
    'Energy & Focus',
    'Late Night',
    'Chill',
  ];

  static const Map<String, List<String>> _categoryAliases =
      <String, List<String>>{
        'ai curated': <String>['AI Curated', 'AI Synthesized'],
        'ai synthesized': <String>['AI Synthesized', 'AI Curated'],
        'energy & focus': <String>[
          'Energy & Focus',
          'Focus & Flow',
          'Energetic Cardio',
        ],
        'focus & flow': <String>['Focus & Flow', 'Energy & Focus'],
        'chill': <String>['Chill', 'Ambient & Lo-Fi', 'Late Night'],
      };

  /// Builds the Home Discovery feed filtered by [category] and personalized
  /// when [userId] is authenticated.
  Future<HomeFeedResponseModel> getHomeFeed({
    String? userId,
    String? category,
  }) async {
    final activeCategory = _normalizeCategory(category);
    final catalogTracks = await _fetchTracksForCategory(activeCategory);

    final favoriteGenres = userId != null
        ? await _repository.fetchUserFavoriteGenres(userId)
        : const <String>[];
    final recentlyPlayedRecords = userId != null
        ? await _repository.fetchRecentlyPlayedTracks(userId, limit: 8)
        : const <CatalogTrackRecord>[];
    final likedIds = userId != null
        ? await _repository.fetchLikedTrackIds(userId)
        : const <String>{};

    final featuredRecord = _pickFeatured(catalogTracks);
    final recommendedEntries = _buildRecommendations(
      tracks: catalogTracks,
      favoriteGenres: favoriteGenres,
      likedIds: likedIds,
      featuredId: featuredRecord?.trackId,
    );
    final trendingEntries = _buildTrending(
      tracks: catalogTracks,
      likedIds: likedIds,
    );
    final recentlyPlayedJson = recentlyPlayedRecords
        .map((t) => t.toApiJson(isLiked: likedIds.contains(t.trackId)))
        .toList(growable: false);

    final featuredJson = featuredRecord?.toApiJson(
      isLiked: likedIds.contains(featuredRecord.trackId),
    );

    final (insightTitle, insightMessage) = _buildInsight(
      favoriteGenres: favoriteGenres,
      recentlyPlayed: recentlyPlayedRecords,
      likedCount: likedIds.length,
    );

    final sections = <Map<String, Object?>>[
      if (featuredRecord != null)
        <String, Object?>{
          'id': 'featured',
          'title': 'Featured Session',
          'subtitle': featuredRecord.subtitle ?? 'Curated listening focus',
          'itemIds': <String>[featuredRecord.trackId],
        },
      <String, Object?>{
        'id': 'recently_played',
        'title': 'Recently Resonated',
        'subtitle': 'Instant playback continuity',
        'itemIds': recentlyPlayedRecords
            .map((t) => t.trackId)
            .toList(growable: false),
      },
      <String, Object?>{
        'id': 'recommended',
        'title': 'Unexplored Frequencies',
        'subtitle': favoriteGenres.isNotEmpty
            ? 'Personalized from your selected genres'
            : 'Curated listening recommendations',
        'itemIds': recommendedEntries
            .map((t) => t['id'])
            .whereType<String>()
            .toList(growable: false),
      },
      <String, Object?>{
        'id': 'trending',
        'title': 'Trending in AI Synthesis',
        'subtitle': 'Top audio this week',
        'itemIds': trendingEntries
            .map((t) => t['id'])
            .whereType<String>()
            .toList(growable: false),
      },
    ];

    return HomeFeedResponseModel(
      activeCategory: activeCategory,
      categories: defaultCategories,
      featured: featuredJson,
      recentlyPlayed: recentlyPlayedJson,
      recommended: recommendedEntries,
      trending: trendingEntries,
      insightTitle: insightTitle,
      insightMessage: insightMessage,
      sections: sections,
    );
  }

  /// Returns personalized discovery recommendations with match explanations
  /// (SRS FR-DISC-01, FR-DISC-02) backed by `tracks`, `users`, `liked_tracks`,
  /// and `listening_history`.
  Future<Map<String, Object?>> getDiscoveryRecommendations({
    String? userId,
    String? category,
    int limit = 20,
  }) async {
    final activeCategory = _normalizeCategory(category);
    final tracks = await _fetchTracksForCategory(activeCategory);
    final favoriteGenres = userId != null
        ? await _repository.fetchUserFavoriteGenres(userId)
        : const <String>[];
    final likedIds = userId != null
        ? await _repository.fetchLikedTrackIds(userId)
        : const <String>{};
    final recentIds = userId != null
        ? (await _repository.fetchRecentlyPlayedTracks(
            userId,
            limit: 10,
          )).map((t) => t.trackId).toSet()
        : const <String>{};

    final normalizedPrefs = favoriteGenres.map((g) => g.toLowerCase()).toSet();
    final scored =
        <({CatalogTrackRecord track, double score, String reason})>[];

    for (final track in tracks) {
      String? matchedGenre;
      for (final genre in track.genres) {
        if (normalizedPrefs.contains(genre.toLowerCase())) {
          matchedGenre = genre;
          break;
        }
      }
      final isRecent = recentIds.contains(track.trackId);
      final baseNormalized = (track.trendingScore.clamp(0, 1000)) / 1000.0;
      final score =
          (matchedGenre != null
                  ? 0.72 + baseNormalized * 0.25
                  : (isRecent
                        ? 0.62 + baseNormalized * 0.20
                        : 0.45 + baseNormalized * 0.35))
              .clamp(0.0, 0.99);

      final reason = matchedGenre != null
          ? 'Because you like $matchedGenre'
          : (isRecent
                ? 'Inspired by your recent plays'
                : (track.genres.isNotEmpty
                      ? 'Explore ${track.genres.first}'
                      : 'Trending on Cadence AI'));

      scored.add((track: track, score: score, reason: reason));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));

    final recommendations = scored
        .take(limit.clamp(1, 50))
        .map(
          (entry) => <String, Object?>{
            'id': 'rec_${entry.track.trackId}',
            'trackId': entry.track.trackId,
            'title': entry.track.title,
            'artistId': entry.track.artistId,
            'artistName': entry.track.artistName,
            'albumId': entry.track.albumId,
            'albumTitle': entry.track.albumTitle,
            'audioUrl': entry.track.audioUrl,
            'artworkUrl': entry.track.artworkUrl,
            'durationSeconds': entry.track.durationSeconds,
            'genres': entry.track.genres,
            'categories': entry.track.categories,
            'playCount': entry.track.playCount,
            'isLiked': likedIds.contains(entry.track.trackId),
            'reason': entry.reason,
            'matchScore': double.parse(entry.score.toStringAsFixed(2)),
          },
        )
        .toList(growable: false);

    return <String, Object?>{
      'activeCategory': activeCategory,
      'categories': defaultCategories,
      'favoriteGenres': favoriteGenres,
      'recommendations': recommendations,
    };
  }

  Future<List<CatalogTrackRecord>> _fetchTracksForCategory(
    String activeCategory,
  ) async {
    if (activeCategory == 'All') {
      return _repository.fetchCatalogTracks();
    }
    final direct = await _repository.fetchCatalogTracks(
      category: activeCategory,
    );
    if (direct.isNotEmpty) return direct;

    // Match category aliases and AI-synthesized flag cleanly across unified
    // Screen 19 & Screen 20 filter labels.
    final aliases =
        _categoryAliases[activeCategory.toLowerCase()] ??
        <String>[activeCategory];
    final normalizedAliases = aliases.map((a) => a.toLowerCase()).toSet();
    final allTracks = await _repository.fetchCatalogTracks(limit: 60);

    return allTracks
        .where((track) {
          if (normalizedAliases.contains('ai curated') &&
              track.isAiSynthesized) {
            return true;
          }
          final matchesCategory = track.categories.any(
            (c) => normalizedAliases.contains(c.toLowerCase()),
          );
          final matchesGenre = track.genres.any(
            (g) => normalizedAliases.contains(g.toLowerCase()),
          );
          return matchesCategory || matchesGenre;
        })
        .toList(growable: false);
  }

  /// Records a track play in MongoDB `listening_history` for [userId].
  Future<void> recordPlay({
    required String userId,
    required RecordPlayDto dto,
  }) async {
    final track = await _repository.findTrackById(dto.trackId);
    if (track == null) {
      throw const NotFoundException('Track not found.');
    }
    await _repository.recordListeningHistory(
      userId: userId,
      trackId: dto.trackId,
      listenedSeconds: dto.listenedSeconds,
      source: dto.source,
    );
  }

  /// Toggles like status for [trackId] on [userId]'s library.
  Future<bool> toggleLike({
    required String userId,
    required String trackId,
  }) async {
    final trimmed = trackId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'trackId is required.',
        code: 'invalid_track_id',
      );
    }
    final track = await _repository.findTrackById(trimmed);
    if (track == null) {
      throw const NotFoundException('Track not found.');
    }
    return _repository.toggleTrackLike(userId: userId, trackId: trimmed);
  }

  static String _normalizeCategory(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return 'All';
    for (final cat in defaultCategories) {
      if (cat.toLowerCase() == trimmed.toLowerCase()) return cat;
    }
    return trimmed;
  }

  static CatalogTrackRecord? _pickFeatured(List<CatalogTrackRecord> tracks) {
    if (tracks.isEmpty) return null;
    for (final track in tracks) {
      if (track.isFeatured) return track;
    }
    return tracks.first;
  }

  static List<Map<String, Object?>> _buildRecommendations({
    required List<CatalogTrackRecord> tracks,
    required List<String> favoriteGenres,
    required Set<String> likedIds,
    required String? featuredId,
  }) {
    if (tracks.isEmpty) return const <Map<String, Object?>>[];
    final normalizedPrefs = favoriteGenres.map((g) => g.toLowerCase()).toSet();

    final candidates = tracks
        .where((t) => t.trackId != featuredId)
        .toList(growable: false);
    final pool = candidates.isEmpty ? tracks : candidates;

    // Score tracks by explicit genre preference overlap, then trending score.
    final scored = <({CatalogTrackRecord track, int score, String reason})>[];
    for (final track in pool) {
      String? matchedGenre;
      for (final genre in track.genres) {
        if (normalizedPrefs.contains(genre.toLowerCase())) {
          matchedGenre = genre;
          break;
        }
      }
      final overlapBoost = matchedGenre != null ? 1000 : 0;
      final reason = matchedGenre != null
          ? 'Matches $matchedGenre'
          : (track.genres.isNotEmpty
                ? track.genres.first
                : 'Recommended for you');
      scored.add((
        track: track,
        score: overlapBoost + track.trendingScore,
        reason: reason,
      ));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));

    return scored
        .take(4)
        .map(
          (entry) => entry.track.toApiJson(
            isLiked: likedIds.contains(entry.track.trackId),
            recommendationReason: entry.reason,
          ),
        )
        .toList(growable: false);
  }

  static List<Map<String, Object?>> _buildTrending({
    required List<CatalogTrackRecord> tracks,
    required Set<String> likedIds,
  }) {
    final sorted = List<CatalogTrackRecord>.from(tracks)
      ..sort((a, b) => b.trendingScore.compareTo(a.trendingScore));
    final top = sorted.take(6).toList(growable: false);
    return <Map<String, Object?>>[
      for (var i = 0; i < top.length; i++)
        top[i].toApiJson(
          isLiked: likedIds.contains(top[i].trackId),
          rank: i + 1,
        ),
    ];
  }

  static (String, String) _buildInsight({
    required List<String> favoriteGenres,
    required List<CatalogTrackRecord> recentlyPlayed,
    required int likedCount,
  }) {
    if (recentlyPlayed.isEmpty && favoriteGenres.isEmpty) {
      return (
        'Listening Profile Insight',
        'Play a few tracks or select your favorite genres to personalize '
            'your Cadence AI discovery feed.',
      );
    }

    final genreSummary = favoriteGenres.isNotEmpty
        ? favoriteGenres.take(2).join(' & ')
        : (recentlyPlayed.first.genres.isNotEmpty
              ? recentlyPlayed.first.genres.first
              : 'your recent tracks');
    final sessionCount = recentlyPlayed.length;
    final likesNote = likedCount > 0 ? ' and $likedCount liked tracks' : '';

    return (
      'Listening Profile Insight',
      'Your feed is tuned around $genreSummary based on $sessionCount recent '
          'plays$likesNote.',
    );
  }
}
