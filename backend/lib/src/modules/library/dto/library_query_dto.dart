import '../../../shared/exceptions/api_exception.dart';

/// Supported category tabs for the Main Library screen (SRS Screen 23, FR-LIB-01).
enum LibraryTabFilter {
  all('all', 'All'),
  playlists('playlists', 'Playlists'),
  liked('liked', 'Liked Tracks'),
  downloads('downloads', 'Downloaded'),
  aiSyntheses('ai_syntheses', 'AI Syntheses'),
  artists('artists', 'Artists'),
  albums('albums', 'Albums'),
  recent('recent', 'Recent');

  const LibraryTabFilter(this.id, this.label);

  final String id;
  final String label;

  static LibraryTabFilter parse(String? raw) {
    final normalized = raw?.trim().toLowerCase().replaceAll('-', '_');
    if (normalized == null || normalized.isEmpty) {
      return LibraryTabFilter.all;
    }
    for (final tab in values) {
      if (tab.id == normalized || tab.label.toLowerCase() == normalized) {
        return tab;
      }
    }
    throw BadRequestException(
      'Unsupported library tab "$raw".',
      code: 'invalid_library_tab',
    );
  }
}

/// Supported sorting orders for user library items.
enum LibrarySortOrder {
  recent('recent', 'Recently Added'),
  alphabetical('alphabetical', 'Alphabetical (A–Z)'),
  mostTracks('most_tracks', 'Most Tracks');

  const LibrarySortOrder(this.id, this.label);

  final String id;
  final String label;

  static LibrarySortOrder parse(String? raw) {
    final normalized = raw?.trim().toLowerCase().replaceAll('-', '_');
    if (normalized == null || normalized.isEmpty) {
      return LibrarySortOrder.recent;
    }
    for (final sort in values) {
      if (sort.id == normalized || sort.label.toLowerCase() == normalized) {
        return sort;
      }
    }
    throw BadRequestException(
      'Unsupported library sort order "$raw".',
      code: 'invalid_library_sort',
    );
  }
}

/// Validated query parameters for `GET /api/v1/library`.
class LibraryQueryDto {
  const LibraryQueryDto({
    this.tab = LibraryTabFilter.all,
    this.sort = LibrarySortOrder.recent,
    this.query,
    this.limit = 50,
  });

  final LibraryTabFilter tab;
  final LibrarySortOrder sort;
  final String? query;
  final int limit;

  factory LibraryQueryDto.fromQueryParameters(Map<String, String> params) {
    final tab = LibraryTabFilter.parse(params['tab']);
    final sort = LibrarySortOrder.parse(params['sort']);

    final rawQ = params['q']?.trim();
    final query = (rawQ == null || rawQ.isEmpty) ? null : rawQ;
    if (query != null && query.length > 80) {
      throw const BadRequestException(
        'Search query must be 80 characters or fewer.',
        code: 'invalid_library_query',
      );
    }

    var limit = 50;
    final rawLimit = params['limit']?.trim();
    if (rawLimit != null && rawLimit.isNotEmpty) {
      final parsed = int.tryParse(rawLimit);
      if (parsed == null || parsed < 1 || parsed > 100) {
        throw const BadRequestException(
          'limit must be an integer between 1 and 100.',
          code: 'invalid_limit',
        );
      }
      limit = parsed;
    }

    return LibraryQueryDto(tab: tab, sort: sort, query: query, limit: limit);
  }
}

/// Supported sort orders for `GET /api/v1/library/liked` (SRS Screen 21).
enum LikedSongsSortOrder {
  recent('recent', 'Recently Liked'),
  alphabetical('alphabetical', 'Title (A–Z)'),
  artist('artist', 'Artist (A–Z)'),
  duration('duration', 'Duration');

  const LikedSongsSortOrder(this.id, this.label);

  final String id;
  final String label;

  static LikedSongsSortOrder parse(String? raw) {
    final normalized = raw?.trim().toLowerCase().replaceAll('-', '_');
    if (normalized == null || normalized.isEmpty) {
      return LikedSongsSortOrder.recent;
    }
    for (final sort in values) {
      if (sort.id == normalized || sort.label.toLowerCase() == normalized) {
        return sort;
      }
    }
    throw BadRequestException(
      'Unsupported liked songs sort order "$raw".',
      code: 'invalid_liked_sort',
    );
  }
}

/// Supported filter modes for `GET /api/v1/library/liked`.
enum LikedSongsFilter {
  all('all', 'All'),
  aiSynthesized('ai_synthesized', 'AI Synthesized'),
  genre('genre', 'Genre');

  const LikedSongsFilter(this.id, this.label);

  final String id;
  final String label;

  static LikedSongsFilter parse(String? raw) {
    final normalized = raw?.trim().toLowerCase().replaceAll('-', '_');
    if (normalized == null || normalized.isEmpty) {
      return LikedSongsFilter.all;
    }
    for (final filter in values) {
      if (filter.id == normalized || filter.label.toLowerCase() == normalized) {
        return filter;
      }
    }
    throw BadRequestException(
      'Unsupported liked songs filter "$raw".',
      code: 'invalid_liked_filter',
    );
  }
}

/// Validated query parameters for `GET /api/v1/library/liked`.
class LikedSongsQueryDto {
  const LikedSongsQueryDto({
    this.sort = LikedSongsSortOrder.recent,
    this.filter = LikedSongsFilter.all,
    this.genre,
    this.query,
    this.limit = 100,
  });

  final LikedSongsSortOrder sort;
  final LikedSongsFilter filter;
  final String? genre;
  final String? query;
  final int limit;

  factory LikedSongsQueryDto.fromQueryParameters(Map<String, String> params) {
    final sort = LikedSongsSortOrder.parse(params['sort']);
    var filter = LikedSongsFilter.parse(params['filter']);

    final rawGenre = params['genre']?.trim();
    final genre = (rawGenre == null || rawGenre.isEmpty) ? null : rawGenre;
    if (genre != null && genre.length > 60) {
      throw const BadRequestException(
        'Genre filter must be 60 characters or fewer.',
        code: 'invalid_liked_genre',
      );
    }
    if (genre != null && filter == LikedSongsFilter.all) {
      filter = LikedSongsFilter.genre;
    }

    final rawQ = params['q']?.trim();
    final query = (rawQ == null || rawQ.isEmpty) ? null : rawQ;
    if (query != null && query.length > 80) {
      throw const BadRequestException(
        'Search query must be 80 characters or fewer.',
        code: 'invalid_liked_query',
      );
    }

    var limit = 100;
    final rawLimit = params['limit']?.trim();
    if (rawLimit != null && rawLimit.isNotEmpty) {
      final parsed = int.tryParse(rawLimit);
      if (parsed == null || parsed < 1 || parsed > 200) {
        throw const BadRequestException(
          'limit must be an integer between 1 and 200.',
          code: 'invalid_limit',
        );
      }
      limit = parsed;
    }

    return LikedSongsQueryDto(
      sort: sort,
      filter: filter,
      genre: genre,
      query: query,
      limit: limit,
    );
  }
}

/// Supported sort orders for `GET /api/v1/library/albums` (SRS FR-LIB-01, FR-ALB-01).
enum SavedAlbumsSortOrder {
  recent('recent', 'Recently Saved'),
  alphabetical('alphabetical', 'Title (A–Z)'),
  artist('artist', 'Artist (A–Z)'),
  releaseYear('release_year', 'Release Year');

  const SavedAlbumsSortOrder(this.id, this.label);

  final String id;
  final String label;

  static SavedAlbumsSortOrder parse(String? raw) {
    final normalized = raw?.trim().toLowerCase().replaceAll('-', '_');
    if (normalized == null || normalized.isEmpty) {
      return SavedAlbumsSortOrder.recent;
    }
    for (final sort in values) {
      if (sort.id == normalized || sort.label.toLowerCase() == normalized) {
        return sort;
      }
    }
    throw BadRequestException(
      'Unsupported saved albums sort order "$raw".',
      code: 'invalid_albums_sort',
    );
  }
}

/// Validated query parameters for `GET /api/v1/library/albums`.
class SavedAlbumsQueryDto {
  const SavedAlbumsQueryDto({
    this.sort = SavedAlbumsSortOrder.recent,
    this.genre,
    this.query,
    this.limit = 100,
  });

  final SavedAlbumsSortOrder sort;
  final String? genre;
  final String? query;
  final int limit;

  factory SavedAlbumsQueryDto.fromQueryParameters(Map<String, String> params) {
    final sort = SavedAlbumsSortOrder.parse(params['sort']);

    final rawGenre = params['genre']?.trim();
    final genre = (rawGenre == null || rawGenre.isEmpty) ? null : rawGenre;
    if (genre != null && genre.length > 60) {
      throw const BadRequestException(
        'Genre filter must be 60 characters or fewer.',
        code: 'invalid_albums_genre',
      );
    }

    final rawQ = params['q']?.trim();
    final query = (rawQ == null || rawQ.isEmpty) ? null : rawQ;
    if (query != null && query.length > 80) {
      throw const BadRequestException(
        'Search query must be 80 characters or fewer.',
        code: 'invalid_albums_query',
      );
    }

    var limit = 100;
    final rawLimit = params['limit']?.trim();
    if (rawLimit != null && rawLimit.isNotEmpty) {
      final parsed = int.tryParse(rawLimit);
      if (parsed == null || parsed < 1 || parsed > 200) {
        throw const BadRequestException(
          'limit must be an integer between 1 and 200.',
          code: 'invalid_limit',
        );
      }
      limit = parsed;
    }

    return SavedAlbumsQueryDto(
      sort: sort,
      genre: genre,
      query: query,
      limit: limit,
    );
  }
}
