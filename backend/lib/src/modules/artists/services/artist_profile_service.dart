import '../../../shared/exceptions/api_exception.dart';
import '../../albums/models/album_details_model.dart';
import '../dto/artist_discography_query_dto.dart';
import '../models/artist_profile_model.dart';
import '../repositories/artist_profile_repository.dart';

/// Business logic for assembling Artist Profile details from canonical MongoDB
/// catalog collections (`artists`, `tracks`, `albums`, `playlists`) with
/// optional authenticated follow/like projections (SRS FR-ART-01, FR-LIB-04,
/// BR-002).
class ArtistProfileService {
  const ArtistProfileService(this._repository);

  final ArtistProfileRepository _repository;

  /// Resolves an artist's profile, biography, popular tracks, discography,
  /// public/owned appears-on playlists, related artists, and optional
  /// authenticated `isFollowing` / per-track `isLiked` states. Strictly read-only.
  Future<Map<String, Object?>> getArtistProfile({
    required String artistId,
    String? userId,
  }) async {
    final trimmed = artistId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'artistId is required.',
        code: 'invalid_artist_id',
      );
    }

    final artist = await _repository.findArtistById(trimmed);
    if (artist == null) {
      throw const NotFoundException('Artist not found.');
    }

    final popularTracks = await _repository.findPopularTracksByArtist(
      artist.artistId,
      limit: 10,
    );
    final albums = await _repository.findAlbumsByArtist(artist.artistId);

    final trackIds = popularTracks
        .map((t) => t.trackId)
        .toList(growable: false);

    final appearsOn = await _repository.findAppearsOnPlaylists(
      trackIds: trackIds,
      userId: userId,
      limit: 6,
    );

    final genreSet = <String>{...artist.genres};
    for (final track in popularTracks) {
      for (final g in track.genres) {
        if (g.trim().isNotEmpty) genreSet.add(g.trim());
      }
    }

    final relatedArtists = await _repository.findRelatedArtists(
      artistId: artist.artistId,
      genres: genreSet.toList(growable: false),
      limit: 8,
    );

    final isFollowing = (userId != null && userId.isNotEmpty)
        ? await _repository.isFollowingArtist(
            userId: userId,
            artistId: artist.artistId,
          )
        : false;
    final likedIds = (userId != null && userId.isNotEmpty)
        ? await _repository.findLikedTrackIds(
            userId: userId,
            trackIds: trackIds,
          )
        : const <String>{};

    final rankedTracks = <ArtistPopularTrackEntry>[
      for (var i = 0; i < popularTracks.length; i++)
        ArtistPopularTrackEntry(
          rank: i + 1,
          track: popularTracks[i],
          isLiked: likedIds.contains(popularTracks[i].trackId),
        ),
    ];

    return <String, Object?>{
      'artist': <String, Object?>{
        ...artist.toApiJson(),
        'genres': genreSet.toList(growable: false),
      },
      'popularTracks': rankedTracks
          .map((t) => t.toApiJson())
          .toList(growable: false),
      'albums': albums.map(artistAlbumToApiJson).toList(growable: false),
      'appearsOn': appearsOn.map((p) => p.toApiJson()).toList(growable: false),
      'relatedArtists': relatedArtists
          .map((a) => a.toApiJson())
          .toList(growable: false),
      'totalTracks': rankedTracks.length,
      'totalAlbums': albums.length,
      'isFollowing': isFollowing,
    };
  }

  /// Resolves an artist's complete discography from canonical MongoDB `artists`
  /// and `albums` collections with category filtering, sorting, pagination,
  /// chronological era metadata, and optional authenticated `isSaved` state.
  Future<Map<String, Object?>> getArtistDiscography({
    required String artistId,
    required ArtistDiscographyQueryDto query,
    String? userId,
  }) async {
    final trimmed = artistId.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException(
        'artistId is required.',
        code: 'invalid_artist_id',
      );
    }

    final artist = await _repository.findArtistById(trimmed);
    if (artist == null) {
      throw const NotFoundException('Artist not found.');
    }

    final allReleases = await _repository.findAlbumsByArtist(artist.artistId);

    var albumsCount = 0;
    var singlesEpsCount = 0;
    var compilationsCount = 0;
    var totalTracks = 0;
    final eraReleasesByYear = <int, List<AlbumRecord>>{};

    for (final release in allReleases) {
      totalTracks += release.trackIds.length;
      final type = release.effectiveReleaseType;
      if (type == 'album') {
        albumsCount++;
      } else if (type == 'ep' || type == 'single') {
        singlesEpsCount++;
      } else {
        compilationsCount++;
      }
      if (release.releaseYear != null) {
        eraReleasesByYear
            .putIfAbsent(release.releaseYear!, () => <AlbumRecord>[])
            .add(release);
      }
    }

    final sortedYears = eraReleasesByYear.keys.toList()..sort();
    final eras = <Map<String, Object?>>[
      for (final year in sortedYears)
        <String, Object?>{
          'year': year,
          'releaseCount': eraReleasesByYear[year]!.length,
          'primaryGenre': _dominantGenreForEra(
            eraReleasesByYear[year]!,
            artist.genres,
          ),
        },
    ];

    Iterable<AlbumRecord> filtered = allReleases;
    switch (query.category) {
      case DiscographyCategoryFilter.albums:
        filtered = filtered.where((r) => r.effectiveReleaseType == 'album');
      case DiscographyCategoryFilter.singlesEps:
        filtered = filtered.where(
          (r) =>
              r.effectiveReleaseType == 'ep' ||
              r.effectiveReleaseType == 'single',
        );
      case DiscographyCategoryFilter.compilations:
        filtered = filtered.where(
          (r) =>
              r.effectiveReleaseType != 'album' &&
              r.effectiveReleaseType != 'ep' &&
              r.effectiveReleaseType != 'single',
        );
      case DiscographyCategoryFilter.all:
        break;
    }

    final needle = query.query?.toLowerCase();
    if (needle != null && needle.isNotEmpty) {
      filtered = filtered.where(
        (r) =>
            r.title.toLowerCase().contains(needle) ||
            r.genres.any((g) => g.toLowerCase().contains(needle)) ||
            (r.releaseYear?.toString().contains(needle) ?? false) ||
            r.effectiveReleaseType.contains(needle),
      );
    }

    final sorted = _sortReleases(filtered.toList(growable: false), query.sort);
    final totalItems = sorted.length;
    final totalPages = totalItems == 0
        ? 1
        : ((totalItems + query.limit - 1) ~/ query.limit);
    final offset = (query.page - 1) * query.limit;
    final pageSlice = offset >= totalItems
        ? const <AlbumRecord>[]
        : sorted.skip(offset).take(query.limit).toList(growable: false);

    final savedIds =
        (userId != null && userId.isNotEmpty && pageSlice.isNotEmpty)
        ? await _repository.findSavedAlbumIds(
            userId: userId,
            albumIds: pageSlice.map((r) => r.albumId).toList(growable: false),
          )
        : const <String>{};

    return <String, Object?>{
      'artist': artist.toApiJson(),
      'activeFilter': query.category.id,
      'activeSort': query.sort.id,
      'query': query.query,
      'counts': <String, Object?>{
        'all': allReleases.length,
        'albums': albumsCount,
        'singlesEps': singlesEpsCount,
        'compilations': compilationsCount,
        'totalTracks': totalTracks,
      },
      'eras': eras,
      'pagination': <String, Object?>{
        'page': query.page,
        'limit': query.limit,
        'totalItems': totalItems,
        'totalPages': totalPages,
        'hasMore': query.page < totalPages,
      },
      'releases': <Map<String, Object?>>[
        for (final release in pageSlice)
          <String, Object?>{
            ...artistAlbumToApiJson(release),
            'isSaved': savedIds.contains(release.albumId),
          },
      ],
    };
  }

  static List<AlbumRecord> _sortReleases(
    List<AlbumRecord> list,
    DiscographySortOrder sort,
  ) {
    final copy = List<AlbumRecord>.of(list);
    switch (sort) {
      case DiscographySortOrder.oldest:
        copy.sort((a, b) {
          final yearCmp = (a.releaseYear ?? 9999).compareTo(
            b.releaseYear ?? 9999,
          );
          if (yearCmp != 0) return yearCmp;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
      case DiscographySortOrder.alphabetical:
        copy.sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        );
      case DiscographySortOrder.mostTracks:
        copy.sort((a, b) {
          final trackCmp = b.trackIds.length.compareTo(a.trackIds.length);
          if (trackCmp != 0) return trackCmp;
          return (b.releaseYear ?? 0).compareTo(a.releaseYear ?? 0);
        });
      case DiscographySortOrder.latest:
        copy.sort((a, b) {
          final yearCmp = (b.releaseYear ?? 0).compareTo(a.releaseYear ?? 0);
          if (yearCmp != 0) return yearCmp;
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
        });
    }
    return copy;
  }

  static String _dominantGenreForEra(
    List<AlbumRecord> releases,
    List<String> artistGenres,
  ) {
    final counts = <String, int>{};
    for (final release in releases) {
      for (final g in release.genres) {
        final trimmed = g.trim();
        if (trimmed.isNotEmpty) {
          counts[trimmed] = (counts[trimmed] ?? 0) + 1;
        }
      }
    }
    if (counts.isNotEmpty) {
      final ranked = counts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return ranked.first.key;
    }
    return artistGenres.isNotEmpty ? artistGenres.first : 'Catalog Release';
  }
}
