import '../../music_player/models/track_model.dart';

/// Represents a unified search result item (track, artist, album, or playlist).
class SearchResultModel {
  const SearchResultModel({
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
  final String type;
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

  bool get hasStemsTag => tags.any((t) => t.toLowerCase().contains('stem'));

  String get formattedDuration {
    if (durationSeconds <= 0) return '';
    final minutes = durationSeconds ~/ 60;
    final seconds = durationSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  /// Converts a track search result into a playable [TrackModel].
  TrackModel toTrackModel() {
    return TrackModel(
      id: id,
      title: title,
      artistId: artistId ?? '',
      artistName: artistName ?? subtitle,
      albumId: albumId,
      audioUrl: audioUrl ?? '',
      artworkUrl: imageUrl,
      durationSeconds: durationSeconds,
    );
  }

  factory SearchResultModel.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    final rawTags = map['tags'];
    final rawMoods = map['moods'];
    return SearchResultModel(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      subtitle: map['subtitle'] as String? ?? '',
      type: map['type'] as String? ?? 'track',
      imageUrl: map['imageUrl'] as String?,
      artistId: map['artistId'] as String?,
      artistName: map['artistName'] as String?,
      albumId: map['albumId'] as String?,
      audioUrl: map['audioUrl'] as String?,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      tags: rawTags is List
          ? rawTags.whereType<String>().toList(growable: false)
          : const <String>[],
      moods: rawMoods is List
          ? rawMoods.whereType<String>().toList(growable: false)
          : const <String>[],
      bpm: (map['bpm'] as num?)?.toInt(),
      tuningHz: (map['tuningHz'] as num?)?.toInt(),
      releaseYear: (map['releaseYear'] as num?)?.toInt(),
      isAiSynthesized: map['isAiSynthesized'] as bool? ?? false,
      isLossless: map['isLossless'] as bool? ?? false,
      isInstrumental: map['isInstrumental'] as bool? ?? false,
      popularityScore: (map['popularityScore'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'type': type,
      'imageUrl': imageUrl,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'audioUrl': audioUrl,
      'durationSeconds': durationSeconds,
      'genres': genres,
      'tags': tags,
      'moods': moods,
      'bpm': bpm,
      'tuningHz': tuningHz,
      'releaseYear': releaseYear,
      'isAiSynthesized': isAiSynthesized,
      'isLossless': isLossless,
      'isInstrumental': isInstrumental,
      'popularityScore': popularityScore,
    };
  }
}

/// Active search filtering and sorting configuration (SRS FR-SEARCH-03 &
/// Screen 37 `Filter & Refine Flow`).
class SearchFilterOptions {
  const SearchFilterOptions({
    this.contentTypes = const <String>{},
    this.sort = 'relevance',
    this.genre,
    this.minBpm,
    this.maxBpm,
    this.tuningHz,
    this.aiOnly = false,
    this.losslessOnly = false,
    this.instrumentalOnly = false,
    this.moods = const <String>{},
    this.timeline = 'anytime',
  });

  static const int bpmMinBound = 60;
  static const int bpmMaxBound = 180;

  /// Canonical Stitch content types backed by backend collections / tags.
  static const List<String> supportedContentTypes = <String>[
    'Tracks',
    'Playlists',
    'Artists',
    'Albums',
    'AI Stems',
    'Live Sets',
  ];

  /// Multi-selected content types; empty means all categories.
  final Set<String> contentTypes;
  final String sort; // relevance | popular | title
  final String? genre;
  final int? minBpm;
  final int? maxBpm;
  final int? tuningHz; // 440 | 432 | 6 | 528
  final bool aiOnly;
  final bool losslessOnly;
  final bool instrumentalOnly;
  final Set<String> moods;
  final String timeline; // anytime | this_year | last_30d | 2020_2023

  /// Single-category chip label synchronized with `SearchFilterChips`.
  String get type {
    if (contentTypes.length == 1) {
      final only = contentTypes.first;
      if (const <String>{
        'Tracks',
        'Artists',
        'Albums',
        'Playlists',
      }.contains(only)) {
        return only;
      }
    }
    return 'All';
  }

  bool get hasGenreFilter =>
      genre != null && genre!.trim().isNotEmpty && genre != 'All';

  bool get hasBpmFilter =>
      (minBpm != null && minBpm! > bpmMinBound) ||
      (maxBpm != null && maxBpm! < bpmMaxBound);

  bool get hasTuningFilter => tuningHz != null;

  bool get hasTimelineFilter => timeline.isNotEmpty && timeline != 'anytime';

  bool get hasContentTypeFilter => contentTypes.isNotEmpty;

  /// Count of non-default advanced calibration & filter selections (excluding
  /// a single quick category chip selection handled inline).
  int get advancedFilterCount {
    var count = 0;
    if (contentTypes.length > 1 ||
        (contentTypes.length == 1 && type == 'All')) {
      count += contentTypes.length;
    }
    if (sort != 'relevance') count++;
    if (hasGenreFilter) count++;
    if (hasBpmFilter) count++;
    if (hasTuningFilter) count++;
    if (aiOnly) count++;
    if (losslessOnly) count++;
    if (instrumentalOnly) count++;
    count += moods.length;
    if (hasTimelineFilter) count++;
    return count;
  }

  /// Total non-default selections across all filter groups.
  int get totalActiveCount {
    var count = contentTypes.length;
    if (sort != 'relevance') count++;
    if (hasGenreFilter) count++;
    if (hasBpmFilter) count++;
    if (hasTuningFilter) count++;
    if (aiOnly) count++;
    if (losslessOnly) count++;
    if (instrumentalOnly) count++;
    count += moods.length;
    if (hasTimelineFilter) count++;
    return count;
  }

  bool get hasAdvancedFilters => advancedFilterCount > 0;

  /// Whether at least one metadata filter is active that can narrow catalog
  /// results even without a typed text query.
  bool get hasQueryableFilters =>
      hasContentTypeFilter ||
      hasGenreFilter ||
      hasBpmFilter ||
      hasTuningFilter ||
      aiOnly ||
      losslessOnly ||
      instrumentalOnly ||
      moods.isNotEmpty ||
      hasTimelineFilter;

  /// Converts UI content type labels into backend API tokens.
  List<String> get apiTypes {
    return contentTypes
        .map((label) {
          switch (label.toLowerCase()) {
            case 'tracks':
              return 'track';
            case 'playlists':
              return 'playlist';
            case 'artists':
              return 'artist';
            case 'albums':
              return 'album';
            case 'ai stems':
              return 'ai_stems';
            case 'live sets':
              return 'live_sets';
            default:
              return label.toLowerCase();
          }
        })
        .toList(growable: false);
  }

  SearchFilterOptions copyWith({
    String? type,
    Set<String>? contentTypes,
    String? sort,
    String? genre,
    bool clearGenre = false,
    int? minBpm,
    int? maxBpm,
    bool clearBpm = false,
    int? tuningHz,
    bool clearTuning = false,
    bool? aiOnly,
    bool? losslessOnly,
    bool? instrumentalOnly,
    Set<String>? moods,
    String? timeline,
  }) {
    Set<String> resolvedTypes = contentTypes ?? this.contentTypes;
    if (type != null && contentTypes == null) {
      resolvedTypes = type == 'All' ? const <String>{} : <String>{type};
    }

    return SearchFilterOptions(
      contentTypes: Set<String>.unmodifiable(resolvedTypes),
      sort: sort ?? this.sort,
      genre: clearGenre ? null : (genre ?? this.genre),
      minBpm: clearBpm ? null : (minBpm ?? this.minBpm),
      maxBpm: clearBpm ? null : (maxBpm ?? this.maxBpm),
      tuningHz: clearTuning ? null : (tuningHz ?? this.tuningHz),
      aiOnly: aiOnly ?? this.aiOnly,
      losslessOnly: losslessOnly ?? this.losslessOnly,
      instrumentalOnly: instrumentalOnly ?? this.instrumentalOnly,
      moods: Set<String>.unmodifiable(moods ?? this.moods),
      timeline: timeline ?? this.timeline,
    );
  }
}

/// Persisted recent search entry returned by `/api/v1/search/recent` or
/// `/api/v1/search/explore`.
class RecentSearchItem {
  const RecentSearchItem({
    required this.id,
    required this.query,
    this.category = 'all',
    this.createdAt,
  });

  final String id;
  final String query;
  final String category;
  final DateTime? createdAt;

  factory RecentSearchItem.fromMap(Map<String, dynamic> map) {
    return RecentSearchItem(
      id: map['id'] as String? ?? '',
      query: map['query'] as String? ?? '',
      category: map['category'] as String? ?? 'all',
      createdAt: map['createdAt'] is String
          ? DateTime.tryParse(map['createdAt'] as String)
          : null,
    );
  }
}

/// Curated sound archetype tile shown in the Search & Explore grid.
class SoundArchetypeItem {
  const SoundArchetypeItem({
    required this.id,
    required this.tag,
    required this.title,
    required this.subtitle,
    required this.query,
    this.accent = 'primary',
    this.layout = 'compact',
  });

  final String id;
  final String tag;
  final String title;
  final String subtitle;
  final String query;
  final String accent;
  final String layout; // hero | compact | wide

  factory SoundArchetypeItem.fromMap(Map<String, dynamic> map) {
    return SoundArchetypeItem(
      id: map['id'] as String? ?? '',
      tag: map['tag'] as String? ?? '',
      title: map['title'] as String? ?? '',
      subtitle: map['subtitle'] as String? ?? '',
      query: map['query'] as String? ?? '',
      accent: map['accent'] as String? ?? 'primary',
      layout: map['layout'] as String? ?? 'compact',
    );
  }
}

/// Search prompt suggestion pill displayed in the AI Sound Radar section.
class RadarPromptItem {
  const RadarPromptItem({required this.query, this.accent = 'primary'});

  final String query;
  final String accent;

  factory RadarPromptItem.fromMap(Map<String, dynamic> map) {
    return RadarPromptItem(
      query: map['query'] as String? ?? '',
      accent: map['accent'] as String? ?? 'primary',
    );
  }
}

/// Category result totals returned by `GET /api/v1/search`.
class SearchResultCounts {
  const SearchResultCounts({
    this.tracks = 0,
    this.artists = 0,
    this.albums = 0,
    this.playlists = 0,
    this.total = 0,
  });

  final int tracks;
  final int artists;
  final int albums;
  final int playlists;
  final int total;

  factory SearchResultCounts.fromMap(
    Map<String, dynamic>? map, {
    required List<SearchResultModel> fallbackResults,
  }) {
    if (map == null) {
      return SearchResultCounts(
        tracks: fallbackResults.where((r) => r.type == 'track').length,
        artists: fallbackResults.where((r) => r.type == 'artist').length,
        albums: fallbackResults.where((r) => r.type == 'album').length,
        playlists: fallbackResults.where((r) => r.type == 'playlist').length,
        total: fallbackResults.length,
      );
    }
    final tracks = (map['tracks'] as num?)?.toInt() ?? 0;
    final artists = (map['artists'] as num?)?.toInt() ?? 0;
    final albums = (map['albums'] as num?)?.toInt() ?? 0;
    final playlists = (map['playlists'] as num?)?.toInt() ?? 0;
    final total =
        (map['total'] as num?)?.toInt() ??
        (tracks + artists + albums + playlists);
    return SearchResultCounts(
      tracks: tracks,
      artists: artists,
      albums: albums,
      playlists: playlists,
      total: total,
    );
  }
}

/// Pagination metadata returned by `GET /api/v1/search`.
class SearchPagination {
  const SearchPagination({
    this.page = 1,
    this.limit = 20,
    this.totalItems = 0,
    this.totalPages = 0,
    this.hasMore = false,
  });

  final int page;
  final int limit;
  final int totalItems;
  final int totalPages;
  final bool hasMore;

  factory SearchPagination.fromMap(
    Map<String, dynamic>? map, {
    required int fallbackCount,
  }) {
    if (map == null) {
      return SearchPagination(
        page: 1,
        limit: 20,
        totalItems: fallbackCount,
        totalPages: fallbackCount > 0 ? 1 : 0,
        hasMore: false,
      );
    }
    return SearchPagination(
      page: (map['page'] as num?)?.toInt() ?? 1,
      limit: (map['limit'] as num?)?.toInt() ?? 20,
      totalItems: (map['totalItems'] as num?)?.toInt() ?? fallbackCount,
      totalPages: (map['totalPages'] as num?)?.toInt() ?? 0,
      hasMore: map['hasMore'] as bool? ?? false,
    );
  }
}

/// Structured response for `GET /api/v1/search`.
class SearchQueryResponse {
  const SearchQueryResponse({
    required this.query,
    required this.type,
    this.results = const <SearchResultModel>[],
    this.suggestions = const <String>[],
    this.counts = const SearchResultCounts(),
    this.pagination = const SearchPagination(),
    this.savedRecentSearch,
  });

  final String query;
  final String type;
  final List<SearchResultModel> results;
  final List<String> suggestions;
  final SearchResultCounts counts;
  final SearchPagination pagination;
  final RecentSearchItem? savedRecentSearch;

  factory SearchQueryResponse.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawResults = data['results'] as Iterable? ?? const <dynamic>[];
    final rawSuggestions =
        data['suggestions'] as Iterable? ?? const <dynamic>[];
    final parsedResults = rawResults
        .whereType<Map<String, dynamic>>()
        .map(SearchResultModel.fromMap)
        .toList(growable: false);
    final rawSavedRecent = data['savedRecentSearch'];

    return SearchQueryResponse(
      query: data['query'] as String? ?? '',
      type: data['type'] as String? ?? 'all',
      results: parsedResults,
      suggestions: rawSuggestions.whereType<String>().toList(growable: false),
      counts: SearchResultCounts.fromMap(
        data['counts'] as Map<String, dynamic>?,
        fallbackResults: parsedResults,
      ),
      pagination: SearchPagination.fromMap(
        data['pagination'] as Map<String, dynamic>?,
        fallbackCount: parsedResults.length,
      ),
      savedRecentSearch: rawSavedRecent is Map<String, dynamic>
          ? RecentSearchItem.fromMap(rawSavedRecent)
          : null,
    );
  }
}

/// Explore-mode payload returned by `GET /api/v1/search/explore`.
class SearchExplorePayload {
  const SearchExplorePayload({
    this.promptGenerators = defaultPromptGenerators,
    this.availableGenres = defaultAvailableGenres,
    this.radarPrompts = defaultRadarPrompts,
    this.archetypes = defaultArchetypes,
    this.recentSearches = const <RecentSearchItem>[],
  });

  static const List<String> defaultPromptGenerators = <String>[
    'Cyberpunk 808s',
    '432Hz Binaural',
    'Rainy Neon Highway',
    '125BPM Techno',
    'Lo-Fi Chill',
    'Acoustic Soul',
  ];

  static const List<String> defaultAvailableGenres = <String>[
    'Electronic',
    'Synthwave',
    'Lo-Fi',
    'Ambient',
    'Hip-Hop',
    'Classical',
    'Dream Pop',
    'Acoustic',
  ];

  static const List<RadarPromptItem> defaultRadarPrompts = <RadarPromptItem>[
    RadarPromptItem(query: 'rainy coffee shop in Tokyo', accent: 'primary'),
    RadarPromptItem(query: 'synthwave highway 2am', accent: 'secondary'),
    RadarPromptItem(
      query: 'dramatic sci-fi film score with cellos',
      accent: 'tertiary',
    ),
    RadarPromptItem(query: 'underwater cathedral organ', accent: 'primary'),
  ];

  static const List<SoundArchetypeItem> defaultArchetypes =
      <SoundArchetypeItem>[
        SoundArchetypeItem(
          id: 'neural_electronic',
          tag: 'POPULAR ARCHETYPE',
          title: 'Neural Electronic',
          subtitle: 'Modular synths, glitch beats, and atmospheric breakcore',
          query: 'Electronic',
          accent: 'primary',
          layout: 'hero',
        ),
        SoundArchetypeItem(
          id: 'lofi_ambient',
          tag: 'ALPHA FOCUS',
          title: 'Lo-Fi & Ambient',
          subtitle: 'Warm vinyl dust, muted Rhodes, binaural alpha waves.',
          query: 'Lo-Fi',
          accent: 'tertiary',
          layout: 'compact',
        ),
        SoundArchetypeItem(
          id: 'high_octane_cardio',
          tag: 'HIGH TEMPO',
          title: 'High-Octane Cardio',
          subtitle: 'Drum & bass, peak-hour techno, rhythm surges.',
          query: 'Cardio',
          accent: 'secondary',
          layout: 'compact',
        ),
        SoundArchetypeItem(
          id: 'neo_classical',
          tag: 'CINEMATIC',
          title: 'Neo-Classical',
          subtitle:
              'Cinematic string arrangements, felt piano, filmic crescendos.',
          query: 'Classical',
          accent: 'secondary',
          layout: 'compact',
        ),
        SoundArchetypeItem(
          id: 'hiphop_808',
          tag: 'HEAVY BASS',
          title: 'Hip-Hop & 808',
          subtitle: 'Boom-bap, deep trap, drill rhythms & vocal chops.',
          query: 'Hip-Hop',
          accent: 'primary',
          layout: 'compact',
        ),
        SoundArchetypeItem(
          id: 'indie_psych',
          tag: 'ETHEREAL DRIFT',
          title: 'Indie Psych',
          subtitle: 'Warm tape warbles, lush reverb guitars, and dream pop',
          query: 'Dream Pop',
          accent: 'primary',
          layout: 'wide',
        ),
      ];

  final List<String> promptGenerators;
  final List<String> availableGenres;
  final List<RadarPromptItem> radarPrompts;
  final List<SoundArchetypeItem> archetypes;
  final List<RecentSearchItem> recentSearches;

  factory SearchExplorePayload.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;

    final rawPrompts = data['promptGenerators'] as Iterable?;
    final rawGenres = data['availableGenres'] as Iterable?;
    final rawRadar = data['radarPrompts'] as Iterable?;
    final rawArchetypes = data['archetypes'] as Iterable?;
    final rawRecents = data['recentSearches'] as Iterable?;

    final prompts = rawPrompts?.whereType<String>().toList(growable: false);
    final genres = rawGenres?.whereType<String>().toList(growable: false);
    final radar = rawRadar
        ?.whereType<Map<String, dynamic>>()
        .map(RadarPromptItem.fromMap)
        .toList(growable: false);
    final archetypes = rawArchetypes
        ?.whereType<Map<String, dynamic>>()
        .map(SoundArchetypeItem.fromMap)
        .toList(growable: false);
    final recents =
        rawRecents
            ?.whereType<Map<String, dynamic>>()
            .map(RecentSearchItem.fromMap)
            .toList(growable: false) ??
        const <RecentSearchItem>[];

    return SearchExplorePayload(
      promptGenerators: (prompts != null && prompts.isNotEmpty)
          ? prompts
          : defaultPromptGenerators,
      availableGenres: (genres != null && genres.isNotEmpty)
          ? genres
          : defaultAvailableGenres,
      radarPrompts: (radar != null && radar.isNotEmpty)
          ? radar
          : defaultRadarPrompts,
      archetypes: (archetypes != null && archetypes.isNotEmpty)
          ? archetypes
          : defaultArchetypes,
      recentSearches: recents,
    );
  }
}
