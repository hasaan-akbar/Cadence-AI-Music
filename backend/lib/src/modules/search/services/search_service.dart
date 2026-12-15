import '../../../shared/exceptions/api_exception.dart';
import '../../auth/services/jwt_token_service.dart';
import '../../users/repositories/user_preferences_repository.dart';
import '../dto/save_recent_search_dto.dart';
import '../models/search_models.dart';
import '../repositories/search_repository.dart';

/// Orchestrates unified catalogue search, autocomplete suggestions, Explore
/// archetypes/prompt discovery, and user-owned recent search history.
class SearchService {
  const SearchService({
    required this.repository,
    required this.tokenService,
    this.preferencesRepository,
  });

  final SearchRepositoryContract repository;
  final JwtTokenService tokenService;
  final UserPreferencesRepository? preferencesRepository;

  static const List<String> promptGenerators = <String>[
    'Cyberpunk 808s',
    '432Hz Binaural',
    'Rainy Neon Highway',
    '125BPM Techno',
    'Lo-Fi Chill',
    'Acoustic Soul',
  ];

  static const List<String> availableGenres = <String>[
    'Electronic',
    'Synthwave',
    'Lo-Fi',
    'Ambient',
    'Hip-Hop',
    'Classical',
    'Dream Pop',
    'Acoustic',
  ];

  static const List<Map<String, Object?>> radarPrompts = <Map<String, Object?>>[
    <String, Object?>{
      'query': 'rainy coffee shop in Tokyo',
      'accent': 'primary',
    },
    <String, Object?>{'query': 'synthwave highway 2am', 'accent': 'secondary'},
    <String, Object?>{
      'query': 'dramatic sci-fi film score with cellos',
      'accent': 'tertiary',
    },
    <String, Object?>{
      'query': 'underwater cathedral organ',
      'accent': 'primary',
    },
  ];

  static const List<Map<String, Object?>> soundArchetypes =
      <Map<String, Object?>>[
        <String, Object?>{
          'id': 'neural_electronic',
          'tag': 'POPULAR ARCHETYPE',
          'title': 'Neural Electronic',
          'subtitle': 'Modular synths, glitch beats, and atmospheric breakcore',
          'query': 'Electronic',
          'accent': 'primary',
          'layout': 'hero',
        },
        <String, Object?>{
          'id': 'lofi_ambient',
          'tag': 'ALPHA FOCUS',
          'title': 'Lo-Fi & Ambient',
          'subtitle': 'Warm vinyl dust, muted Rhodes, binaural alpha waves.',
          'query': 'Lo-Fi',
          'accent': 'tertiary',
          'layout': 'compact',
        },
        <String, Object?>{
          'id': 'high_octane_cardio',
          'tag': 'HIGH TEMPO',
          'title': 'High-Octane Cardio',
          'subtitle': 'Drum & bass, peak-hour techno, rhythm surges.',
          'query': 'Cardio',
          'accent': 'secondary',
          'layout': 'compact',
        },
        <String, Object?>{
          'id': 'neo_classical',
          'tag': 'CINEMATIC',
          'title': 'Neo-Classical',
          'subtitle':
              'Cinematic string arrangements, felt piano, filmic crescendos.',
          'query': 'Classical',
          'accent': 'secondary',
          'layout': 'compact',
        },
        <String, Object?>{
          'id': 'hiphop_808',
          'tag': 'HEAVY BASS',
          'title': 'Hip-Hop & 808',
          'subtitle': 'Boom-bap, deep trap, drill rhythms & vocal chops.',
          'query': 'Hip-Hop',
          'accent': 'primary',
          'layout': 'compact',
        },
        <String, Object?>{
          'id': 'indie_psych',
          'tag': 'ETHEREAL DRIFT',
          'title': 'Indie Psych',
          'subtitle': 'Warm tape warbles, lush reverb guitars, and dream pop',
          'query': 'Dream Pop',
          'accent': 'primary',
          'layout': 'wide',
        },
      ];

  /// Executes multi-collection catalog search across tracks, artists, albums,
  /// and authorized playlists with documented SRS & Filter Flow criteria and
  /// offset pagination (`page`, `limit`).
  Future<Map<String, Object?>> search({
    required String rawQuery,
    String? type,
    List<String> types = const <String>[],
    String? sort,
    String? genre,
    int? minBpm,
    int? maxBpm,
    int? tuningHz,
    bool aiOnly = false,
    bool losslessOnly = false,
    bool instrumentalOnly = false,
    List<String> moods = const <String>[],
    String? timeline,
    String? userId,
    int page = 1,
    int limit = 20,
    bool saveHistory = false,
  }) async {
    final query = rawQuery.trim();
    if (query.length > 120) {
      throw const BadRequestException(
        'Search query must be at most 120 characters.',
        code: 'invalid_search_query',
      );
    }
    if (minBpm != null && maxBpm != null && minBpm > maxBpm) {
      throw const BadRequestException(
        'Minimum BPM cannot exceed maximum BPM.',
        code: 'invalid_bpm_range',
      );
    }

    final safePage = page < 1 ? 1 : page;
    final safeLimit = limit.clamp(1, 40);
    final normalizedGenre = genre?.trim();
    final hasGenreFilter =
        normalizedGenre != null &&
        normalizedGenre.isNotEmpty &&
        normalizedGenre.toLowerCase() != 'all';
    final normalizedSort = _normalizeSort(sort);
    final normalizedType = _normalizeType(type);
    final normalizedTypes = _normalizeTypes(
      types,
      fallbackType: normalizedType,
    );
    final normalizedMoods = moods
        .map((m) => m.trim())
        .where((m) => m.isNotEmpty)
        .toList(growable: false);
    final normalizedTimeline = _normalizeTimeline(timeline);
    final activeTuningHz = const <int>{440, 432, 6, 528}.contains(tuningHz)
        ? tuningHz
        : null;

    final wantsTracksBase =
        normalizedTypes.isEmpty || normalizedTypes.contains('track');
    final wantsAiStems = normalizedTypes.contains('ai_stems');
    final wantsLiveSets = normalizedTypes.contains('live_sets');
    final wantsTracks = wantsTracksBase || wantsAiStems || wantsLiveSets;
    final requiredTrackTags = <String>[
      if (!wantsTracksBase && wantsAiStems) 'AI Stems',
      if (!wantsTracksBase && wantsLiveSets) 'Live Sets',
    ];

    final criteria = SearchTrackCriteria(
      genre: hasGenreFilter ? normalizedGenre : null,
      minBpm: minBpm,
      maxBpm: maxBpm,
      tuningHz: activeTuningHz,
      aiOnly: aiOnly,
      losslessOnly: losslessOnly,
      instrumentalOnly: instrumentalOnly,
      moods: normalizedMoods,
      timeline: normalizedTimeline == 'anytime' ? null : normalizedTimeline,
      requiredTags: requiredTrackTags,
    );

    final hasExplicitTypes = normalizedTypes.isNotEmpty;
    if (query.isEmpty && !criteria.hasTrackFilters && !hasExplicitTypes) {
      return <String, Object?>{
        'query': '',
        'type': normalizedType,
        'types': const <String>[],
        'sort': normalizedSort,
        'genre': null,
        'minBpm': null,
        'maxBpm': null,
        'tuningHz': null,
        'aiOnly': false,
        'losslessOnly': false,
        'instrumentalOnly': false,
        'moods': const <String>[],
        'timeline': 'anytime',
        'results': const <Object?>[],
        'suggestions': const <String>[],
        'counts': const <String, int>{
          'tracks': 0,
          'artists': 0,
          'albums': 0,
          'playlists': 0,
          'total': 0,
        },
        'pagination': <String, Object>{
          'page': safePage,
          'limit': safeLimit,
          'totalItems': 0,
          'totalPages': 0,
          'hasMore': false,
        },
      };
    }

    final offset = (safePage - 1) * safeLimit;
    final fetchWindow = (offset + safeLimit + 1).clamp(safeLimit, 200);
    final activeGenre = hasGenreFilter ? normalizedGenre : null;
    final hasTrackOnlyCalibration =
        minBpm != null ||
        maxBpm != null ||
        activeTuningHz != null ||
        aiOnly ||
        losslessOnly ||
        instrumentalOnly;

    final tracks = wantsTracks
        ? await repository.searchTracks(
            query,
            criteria: criteria,
            limit: fetchWindow,
          )
        : const <SearchItemModel>[];

    final wantsArtists =
        normalizedTypes.isEmpty || normalizedTypes.contains('artist');
    final artists =
        (!hasTrackOnlyCalibration &&
            normalizedTimeline == 'anytime' &&
            wantsArtists)
        ? await repository.searchArtists(
            query,
            genre: activeGenre,
            moods: normalizedMoods,
            limit: fetchWindow,
          )
        : const <SearchItemModel>[];

    final wantsAlbums =
        normalizedTypes.isEmpty || normalizedTypes.contains('album');
    final albums = (!hasTrackOnlyCalibration && wantsAlbums)
        ? await repository.searchAlbums(
            query,
            genre: activeGenre,
            moods: normalizedMoods,
            timeline: normalizedTimeline == 'anytime'
                ? null
                : normalizedTimeline,
            limit: fetchWindow,
          )
        : const <SearchItemModel>[];

    final wantsPlaylists =
        normalizedTypes.isEmpty || normalizedTypes.contains('playlist');
    final playlists =
        (!hasTrackOnlyCalibration &&
            !hasGenreFilter &&
            normalizedMoods.isEmpty &&
            normalizedTimeline == 'anytime' &&
            wantsPlaylists)
        ? await repository.searchPlaylists(
            query,
            userId: userId,
            limit: fetchWindow,
          )
        : const <SearchItemModel>[];

    final combined = <SearchItemModel>[
      ...tracks,
      ...artists,
      ...albums,
      ...playlists,
    ];

    if (normalizedSort == 'popular') {
      combined.sort((a, b) {
        final pop = b.popularityScore.compareTo(a.popularityScore);
        if (pop != 0) return pop;
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    } else if (normalizedSort == 'title') {
      combined.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
    }

    final totalItems = combined.length;
    final totalPages = totalItems == 0 ? 0 : (totalItems / safeLimit).ceil();
    final pageSlice = offset >= totalItems
        ? const <SearchItemModel>[]
        : combined.sublist(offset, (offset + safeLimit).clamp(0, totalItems));
    final hasMore = offset + pageSlice.length < totalItems;

    // Build deduplicated suggestions from matched titles and prompt tags.
    final suggestions = <String>[];
    final seenSuggestions = <String>{if (query.isNotEmpty) query.toLowerCase()};
    for (final item in combined) {
      if (seenSuggestions.add(item.title.toLowerCase())) {
        suggestions.add(item.title);
      }
      if (suggestions.length >= 6) break;
    }
    if (suggestions.length < 6 && query.isNotEmpty) {
      for (final tag in promptGenerators) {
        if (tag.toLowerCase().contains(query.toLowerCase()) &&
            seenSuggestions.add(tag.toLowerCase())) {
          suggestions.add(tag);
        }
        if (suggestions.length >= 6) break;
      }
    }

    // Only write recent search history when explicitly submitted (`save=true`),
    // never during Private Session or when history saving is disabled (SRS §12.2).
    Map<String, Object?>? savedRecentSearch;
    if (saveHistory &&
        safePage == 1 &&
        query.isNotEmpty &&
        userId != null &&
        userId.isNotEmpty) {
      var allowHistoryWrite = true;
      if (preferencesRepository != null) {
        final prefs = await preferencesRepository!.findPreferencesByUserId(
          userId,
        );
        if (prefs != null &&
            (prefs.privateSession || !prefs.saveListeningHistory)) {
          allowHistoryWrite = false;
        }
      }
      if (allowHistoryWrite) {
        savedRecentSearch = await saveRecentSearch(
          userId: userId,
          dto: SaveRecentSearchDto(
            query: query.replaceAll(RegExp(r'\s+'), ' '),
            category: normalizedType,
          ),
        );
      }
    }

    return <String, Object?>{
      'query': query,
      'type': normalizedType,
      'types': normalizedTypes.toList(growable: false),
      'sort': normalizedSort,
      'genre': activeGenre,
      'minBpm': minBpm,
      'maxBpm': maxBpm,
      'tuningHz': activeTuningHz,
      'aiOnly': aiOnly,
      'losslessOnly': losslessOnly,
      'instrumentalOnly': instrumentalOnly,
      'moods': normalizedMoods,
      'timeline': normalizedTimeline,
      'results': pageSlice.map((r) => r.toJson()).toList(growable: false),
      'suggestions': suggestions,
      'savedRecentSearch': ?savedRecentSearch,
      'counts': <String, int>{
        'tracks': tracks.length,
        'artists': artists.length,
        'albums': albums.length,
        'playlists': playlists.length,
        'total': totalItems,
      },
      'pagination': <String, Object>{
        'page': safePage,
        'limit': safeLimit,
        'totalItems': totalItems,
        'totalPages': totalPages,
        'hasMore': hasMore,
      },
    };
  }

  /// Returns Explore screen data (prompt generators, radar prompts, sound
  /// archetypes, available filter genres, and authenticated recent searches).
  Future<Map<String, Object?>> getExplorePayload({String? userId}) async {
    final recents = (userId != null && userId.isNotEmpty)
        ? await repository.fetchRecentSearches(userId, limit: 8)
        : const <RecentSearchRecord>[];

    return <String, Object?>{
      'promptGenerators': promptGenerators,
      'availableGenres': availableGenres,
      'radarPrompts': radarPrompts,
      'archetypes': soundArchetypes,
      'recentSearches': recents.map((r) => r.toJson()).toList(growable: false),
    };
  }

  Future<List<Map<String, Object?>>> listRecentSearches(
    String userId, {
    int limit = 25,
  }) async {
    final safeLimit = limit.clamp(1, 50);
    final recents = await repository.fetchRecentSearches(
      userId,
      limit: safeLimit,
    );
    return recents.map((r) => r.toJson()).toList(growable: false);
  }

  Future<Map<String, Object?>> saveRecentSearch({
    required String userId,
    required SaveRecentSearchDto dto,
  }) async {
    final searchId = 'srch_${tokenService.generateOpaqueToken(byteLength: 12)}';
    final record = await repository.upsertRecentSearch(
      searchId: searchId,
      userId: userId,
      query: dto.query,
      category: dto.category,
    );
    return record.toJson();
  }

  Future<void> deleteRecentSearch({
    required String userId,
    required String searchId,
  }) async {
    final removed = await repository.deleteRecentSearch(
      userId: userId,
      searchId: searchId.trim(),
    );
    if (!removed) {
      throw const NotFoundException('Recent search entry not found.');
    }
  }

  Future<void> clearRecentSearches(String userId) {
    return repository.clearRecentSearches(userId);
  }

  static String _normalizeType(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'track':
      case 'tracks':
        return 'track';
      case 'artist':
      case 'artists':
        return 'artist';
      case 'album':
      case 'albums':
        return 'album';
      case 'playlist':
      case 'playlists':
        return 'playlist';
      default:
        return 'all';
    }
  }

  static Set<String> _normalizeTypes(
    List<String> rawTypes, {
    required String fallbackType,
  }) {
    final normalized = <String>{};
    for (final entry in rawTypes) {
      switch (entry.trim().toLowerCase()) {
        case 'track':
        case 'tracks':
          normalized.add('track');
        case 'artist':
        case 'artists':
          normalized.add('artist');
        case 'album':
        case 'albums':
          normalized.add('album');
        case 'playlist':
        case 'playlists':
          normalized.add('playlist');
        case 'ai_stems':
        case 'ai stems':
          normalized.add('ai_stems');
        case 'live_sets':
        case 'live sets':
          normalized.add('live_sets');
      }
    }
    if (normalized.isEmpty && fallbackType != 'all') {
      normalized.add(fallbackType);
    }
    return normalized;
  }

  static String _normalizeTimeline(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'this_year':
      case 'this year':
        return 'this_year';
      case 'last_30d':
      case 'last 30d':
        return 'last_30d';
      case '2020_2023':
      case '2020–23':
      case '2020-23':
        return '2020_2023';
      default:
        return 'anytime';
    }
  }

  static String _normalizeSort(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'popular':
      case 'trending':
        return 'popular';
      case 'title':
      case 'alphabetical':
        return 'title';
      default:
        return 'relevance';
    }
  }
}
