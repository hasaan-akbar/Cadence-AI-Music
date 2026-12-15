import '../../../shared/exceptions/api_exception.dart';
import '../../users/repositories/user_preferences_repository.dart';
import '../dto/record_play_dto.dart';
import '../models/home_feed_model.dart';
import '../repositories/home_discovery_repository.dart';

/// Business logic for composing personalized Home Discovery feeds, recording
/// listening history, and toggling liked tracks while honoring SRS §12.2
/// user privacy preferences (`privateSession`, `saveListeningHistory`,
/// `personalizationEnabled`).
class HomeDiscoveryService {
  const HomeDiscoveryService(this._repository, {this.preferencesRepository});

  final HomeDiscoveryRepository _repository;
  final UserPreferencesRepository? preferencesRepository;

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

    final prefs = (userId != null && preferencesRepository != null)
        ? await preferencesRepository!.findPreferencesByUserId(userId)
        : null;
    final allowPersonalization = prefs?.personalizationEnabled ?? true;

    final favoriteGenres = (userId != null && allowPersonalization)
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
  /// and structured Stitch discovery sections (`flowSummary`,
  /// `dailyArchetypes`, `similarArtists`, `recommendedAlbums`) backed by
  /// `tracks`, `users`, `liked_tracks`, and `listening_history`
  /// (SRS FR-DISC-01, FR-DISC-02, BR-014, US-12).
  Future<Map<String, Object?>> getDiscoveryRecommendations({
    String? userId,
    String? category,
    String? mood,
    int limit = 20,
  }) async {
    final activeCategory = _normalizeCategory(category);
    final normalizedMood = mood?.trim();
    final hasMood =
        normalizedMood != null &&
        normalizedMood.isNotEmpty &&
        normalizedMood.toLowerCase() != 'all';

    var tracks = await _fetchTracksForCategory(activeCategory);
    if (hasMood) {
      final needle = normalizedMood.toLowerCase();
      tracks = tracks
          .where(
            (t) =>
                t.categories.any((c) => c.toLowerCase().contains(needle)) ||
                t.genres.any((g) => g.toLowerCase().contains(needle)) ||
                t.tags.any((tag) => tag.toLowerCase().contains(needle)),
          )
          .toList(growable: false);
    }

    final prefs = (userId != null && preferencesRepository != null)
        ? await preferencesRepository!.findPreferencesByUserId(userId)
        : null;
    final allowPersonalization = prefs?.personalizationEnabled ?? true;

    final favoriteGenres = (userId != null && allowPersonalization)
        ? await _repository.fetchUserFavoriteGenres(userId)
        : const <String>[];
    final likedIds = userId != null
        ? await _repository.fetchLikedTrackIds(userId)
        : const <String>{};
    final recentTracks = (userId != null && allowPersonalization)
        ? await _repository.fetchRecentlyPlayedTracks(userId, limit: 10)
        : const <CatalogTrackRecord>[];
    final recentIds = recentTracks.map((t) => t.trackId).toSet();
    final recentArtistIds = recentTracks
        .map((t) => t.artistId)
        .where((id) => id.isNotEmpty)
        .toSet();
    final likedArtistIds = allowPersonalization
        ? tracks
              .where(
                (t) => likedIds.contains(t.trackId) && t.artistId.isNotEmpty,
              )
              .map((t) => t.artistId)
              .toSet()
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
      final isLikedArtist = likedArtistIds.contains(track.artistId);
      final isRecentArtist = recentArtistIds.contains(track.artistId);
      final baseNormalized = (track.trendingScore.clamp(0, 1000)) / 1000.0;

      final double score;
      final String reason;
      if (hasMood) {
        score = (0.74 + baseNormalized * 0.24).clamp(0.0, 0.99);
        reason = 'Matches $normalizedMood mood';
      } else if (matchedGenre != null) {
        score = (0.74 + baseNormalized * 0.24).clamp(0.0, 0.99);
        reason = 'Because you like $matchedGenre';
      } else if (isLikedArtist) {
        score = (0.68 + baseNormalized * 0.22).clamp(0.0, 0.99);
        reason = 'Similar to tracks you liked';
      } else if (isRecent || isRecentArtist) {
        score = (0.62 + baseNormalized * 0.22).clamp(0.0, 0.99);
        reason = 'Inspired by your recent plays';
      } else {
        score = (0.45 + baseNormalized * 0.35).clamp(0.0, 0.99);
        reason = track.genres.isNotEmpty
            ? 'Explore ${track.genres.first}'
            : 'Trending on Cadence AI';
      }

      scored.add((track: track, score: score, reason: reason));
    }
    scored.sort((a, b) => b.score.compareTo(a.score));

    final topEntries = scored.take(limit.clamp(1, 50)).toList(growable: false);
    final recommendations = topEntries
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
            'tags': entry.track.tags,
            'bpm': ?entry.track.bpm,
            'isAiSynthesized': entry.track.isAiSynthesized,
            'playCount': entry.track.playCount,
            'isLiked': likedIds.contains(entry.track.trackId),
            'reason': entry.reason,
            'matchScore': double.parse(entry.score.toStringAsFixed(2)),
          },
        )
        .toList(growable: false);

    // Build honest flow summary from actual ranked tracks (SRS §8.2).
    final totalDurationSeconds = topEntries.fold<int>(
      0,
      (sum, e) =>
          sum + (e.track.durationSeconds > 0 ? e.track.durationSeconds : 0),
    );
    final bpmValues = topEntries
        .map((e) => e.track.bpm)
        .whereType<int>()
        .where((b) => b > 0)
        .toList(growable: false);
    final averageBpm = bpmValues.isEmpty
        ? null
        : (bpmValues.reduce((a, b) => a + b) / bpmValues.length).round();

    final flowTitle = activeCategory == 'All'
        ? (favoriteGenres.isNotEmpty
              ? '${favoriteGenres.first} Flow Session'
              : 'Personalized Flow Session')
        : '$activeCategory Flow';
    final moodLabel = hasMood
        ? normalizedMood
        : (favoriteGenres.isNotEmpty
              ? favoriteGenres.take(2).join(' & ')
              : activeCategory);

    // Derive daily archetypes from available categories/genres in catalog.
    final archetypeCounts = <String, ({int count, int? bpm, String genre})>{};
    for (final entry in topEntries) {
      final bucket = entry.track.categories.isNotEmpty
          ? entry.track.categories.first
          : (entry.track.genres.isNotEmpty
                ? entry.track.genres.first
                : 'Curated');
      final prev = archetypeCounts[bucket];
      archetypeCounts[bucket] = (
        count: (prev?.count ?? 0) + 1,
        bpm: prev?.bpm ?? entry.track.bpm,
        genre:
            prev?.genre ??
            (entry.track.genres.isNotEmpty ? entry.track.genres.first : bucket),
      );
    }
    final dailyArchetypes = archetypeCounts.entries
        .take(4)
        .map(
          (e) => <String, Object?>{
            'title': e.key,
            'subtitle': e.value.genre,
            'category': e.key,
            'badge': e.value.bpm != null ? '${e.value.bpm} BPM' : e.value.genre,
            'trackCount': e.value.count,
          },
        )
        .toList(growable: false);

    // Derive unique similar artists from ranked recommendations.
    final seenArtistIds = <String>{};
    final similarArtists = <Map<String, Object?>>[];
    for (final entry in topEntries) {
      final artistId = entry.track.artistId;
      if (artistId.isEmpty || !seenArtistIds.add(artistId)) continue;
      similarArtists.add(<String, Object?>{
        'artistId': artistId,
        'name': entry.track.artistName,
        'genre': entry.track.genres.isNotEmpty
            ? entry.track.genres.first
            : 'Artist',
        'reason': entry.reason,
        'artworkUrl': entry.track.artworkUrl,
      });
      if (similarArtists.length >= 6) break;
    }

    // Derive unique recommended albums from ranked tracks that have albumId.
    final seenAlbumIds = <String>{};
    final recommendedAlbums = <Map<String, Object?>>[];
    for (final entry in topEntries) {
      final albumId = entry.track.albumId;
      if (albumId == null || albumId.isEmpty || !seenAlbumIds.add(albumId)) {
        continue;
      }
      recommendedAlbums.add(<String, Object?>{
        'albumId': albumId,
        'title': entry.track.albumTitle ?? entry.track.title,
        'artistName': entry.track.artistName,
        'artworkUrl': entry.track.artworkUrl,
      });
      if (recommendedAlbums.length >= 6) break;
    }

    return <String, Object?>{
      'activeCategory': activeCategory,
      'activeMood': hasMood ? normalizedMood : null,
      'categories': defaultCategories,
      'favoriteGenres': favoriteGenres,
      'flowSummary': <String, Object?>{
        'title': flowTitle,
        'moodLabel': moodLabel,
        'averageBpm': ?averageBpm,
        'totalDurationSeconds': totalDurationSeconds,
        'trackCount': recommendations.length,
        'hasListeningHistory': recentTracks.isNotEmpty,
        'likedCount': likedIds.length,
      },
      'dailyArchetypes': dailyArchetypes,
      'similarArtists': similarArtists,
      'recommendedAlbums': recommendedAlbums,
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

  /// Records a track play in MongoDB `listening_history` for [userId], unless
  /// the user has enabled `privateSession` or disabled `saveListeningHistory`
  /// (SRS §12.2). Returns `true` when persisted and `false` when suppressed.
  Future<bool> recordPlay({
    required String userId,
    required RecordPlayDto dto,
  }) async {
    final track = await _repository.findTrackById(dto.trackId);
    if (track == null) {
      throw const NotFoundException('Track not found.');
    }
    if (preferencesRepository != null) {
      final prefs = await preferencesRepository!.findPreferencesByUserId(
        userId,
      );
      if (prefs != null &&
          (prefs.privateSession || !prefs.saveListeningHistory)) {
        return false;
      }
    }
    await _repository.recordListeningHistory(
      userId: userId,
      trackId: dto.trackId,
      listenedSeconds: dto.listenedSeconds,
      source: dto.source,
    );
    return true;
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
