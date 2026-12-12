import '../../album/models/album_model.dart';
import '../../music_player/models/track_model.dart';

/// Represents a musical artist profile (SRS FR-ART-01).
class ArtistModel {
  const ArtistModel({
    required this.id,
    required this.name,
    this.bio,
    this.imageUrl,
    this.bannerUrl,
    this.monthlyListeners = 0,
    this.verified = false,
    this.genres = const <String>[],
  });

  final String id;
  final String name;
  final String? bio;
  final String? imageUrl;
  final String? bannerUrl;
  final int monthlyListeners;
  final bool verified;
  final List<String> genres;

  factory ArtistModel.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'] as Iterable? ?? const <dynamic>[];
    return ArtistModel(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      bio: map['bio'] as String?,
      imageUrl: map['imageUrl'] as String?,
      bannerUrl: map['bannerUrl'] as String?,
      monthlyListeners: (map['monthlyListeners'] as num?)?.toInt() ?? 0,
      verified: map['verified'] as bool? ?? false,
      genres: rawGenres.whereType<String>().toList(growable: false),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'bio': bio,
      'imageUrl': imageUrl,
      if (bannerUrl != null) 'bannerUrl': bannerUrl,
      'monthlyListeners': monthlyListeners,
      'verified': verified,
      'genres': genres,
    };
  }
}

/// Ranked popular track entry for an artist profile.
class ArtistTrackItem {
  const ArtistTrackItem({
    required this.rank,
    required this.track,
    this.playCount = 0,
    this.bpm,
    this.isAiSynthesized = false,
    this.isLiked = false,
    this.genres = const <String>[],
  });

  final int rank;
  final TrackModel track;
  final int playCount;
  final int? bpm;
  final bool isAiSynthesized;
  final bool isLiked;
  final List<String> genres;

  String get formattedDuration {
    final secs = track.durationSeconds;
    if (secs <= 0) return '';
    final mins = secs ~/ 60;
    final rem = secs % 60;
    return '$mins:${rem.toString().padLeft(2, '0')}';
  }

  ArtistTrackItem copyWith({bool? isLiked}) {
    return ArtistTrackItem(
      rank: rank,
      track: track,
      playCount: playCount,
      bpm: bpm,
      isAiSynthesized: isAiSynthesized,
      isLiked: isLiked ?? this.isLiked,
      genres: genres,
    );
  }

  factory ArtistTrackItem.fromMap(Map<String, dynamic> map, {int index = 0}) {
    final rawGenres = map['genres'] as Iterable? ?? const <dynamic>[];
    return ArtistTrackItem(
      rank: (map['rank'] as num?)?.toInt() ?? (index + 1),
      track: TrackModel.fromMap(map),
      playCount: (map['playCount'] as num?)?.toInt() ?? 0,
      bpm: (map['bpm'] as num?)?.toInt(),
      isAiSynthesized: map['isAiSynthesized'] as bool? ?? false,
      isLiked: map['isLiked'] as bool? ?? false,
      genres: rawGenres.whereType<String>().toList(growable: false),
    );
  }
}

/// Playlist featuring one or more tracks by this artist.
class ArtistAppearsOnItem {
  const ArtistAppearsOnItem({
    required this.id,
    required this.title,
    this.description,
    this.artworkUrl,
    this.trackCount = 0,
  });

  final String id;
  final String title;
  final String? description;
  final String? artworkUrl;
  final int trackCount;

  factory ArtistAppearsOnItem.fromMap(Map<String, dynamic> map) {
    return ArtistAppearsOnItem(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      description: map['description'] as String?,
      artworkUrl: map['artworkUrl'] as String?,
      trackCount: (map['trackCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Full Artist Profile payload parsed from `GET /api/v1/artists/<artistId>`.
class ArtistProfilePayload {
  const ArtistProfilePayload({
    required this.artist,
    this.popularTracks = const <ArtistTrackItem>[],
    this.albums = const <AlbumModel>[],
    this.appearsOn = const <ArtistAppearsOnItem>[],
    this.relatedArtists = const <ArtistModel>[],
    this.totalTracks = 0,
    this.totalAlbums = 0,
    this.isFollowing = false,
  });

  final ArtistModel artist;
  final List<ArtistTrackItem> popularTracks;
  final List<AlbumModel> albums;
  final List<ArtistAppearsOnItem> appearsOn;
  final List<ArtistModel> relatedArtists;
  final int totalTracks;
  final int totalAlbums;
  final bool isFollowing;

  ArtistProfilePayload copyWith({
    bool? isFollowing,
    List<ArtistTrackItem>? popularTracks,
  }) {
    return ArtistProfilePayload(
      artist: artist,
      popularTracks: popularTracks ?? this.popularTracks,
      albums: albums,
      appearsOn: appearsOn,
      relatedArtists: relatedArtists,
      totalTracks: totalTracks,
      totalAlbums: totalAlbums,
      isFollowing: isFollowing ?? this.isFollowing,
    );
  }

  factory ArtistProfilePayload.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final artistMap = data['artist'] is Map<String, dynamic>
        ? data['artist'] as Map<String, dynamic>
        : data;
    final artist = ArtistModel.fromMap(artistMap);

    final rawTracks = data['popularTracks'] as Iterable? ?? const <dynamic>[];
    final popularTracks = <ArtistTrackItem>[];
    var idx = 0;
    for (final raw in rawTracks) {
      if (raw is Map<String, dynamic>) {
        popularTracks.add(ArtistTrackItem.fromMap(raw, index: idx));
        idx++;
      }
    }

    final rawAlbums = data['albums'] as Iterable? ?? const <dynamic>[];
    final albums = rawAlbums
        .whereType<Map<String, dynamic>>()
        .map(AlbumModel.fromMap)
        .toList(growable: false);

    final rawAppearsOn = data['appearsOn'] as Iterable? ?? const <dynamic>[];
    final appearsOn = rawAppearsOn
        .whereType<Map<String, dynamic>>()
        .map(ArtistAppearsOnItem.fromMap)
        .toList(growable: false);

    final rawRelated = data['relatedArtists'] as Iterable? ?? const <dynamic>[];
    final relatedArtists = rawRelated
        .whereType<Map<String, dynamic>>()
        .map(ArtistModel.fromMap)
        .toList(growable: false);

    return ArtistProfilePayload(
      artist: artist,
      popularTracks: popularTracks,
      albums: albums,
      appearsOn: appearsOn,
      relatedArtists: relatedArtists,
      totalTracks:
          (data['totalTracks'] as num?)?.toInt() ?? popularTracks.length,
      totalAlbums: (data['totalAlbums'] as num?)?.toInt() ?? albums.length,
      isFollowing: data['isFollowing'] as bool? ?? false,
    );
  }
}

/// Discography release entry wrapping canonical [AlbumModel] with release type
/// badge, track count, and authenticated `isSaved` state.
class DiscographyReleaseItem {
  const DiscographyReleaseItem({
    required this.album,
    this.releaseType = 'album',
    this.trackCount = 0,
    this.isSaved = false,
  });

  final AlbumModel album;
  final String releaseType;
  final int trackCount;
  final bool isSaved;

  int get resolvedTrackCount =>
      trackCount > 0 ? trackCount : album.trackIds.length;

  String get displayReleaseType {
    switch (releaseType.toLowerCase()) {
      case 'ep':
        return 'EP';
      case 'single':
        return 'SINGLE';
      case 'compilation':
        return 'COMPILATION';
      case 'remix':
        return 'REMIX';
      default:
        return 'LP • ALBUM';
    }
  }

  DiscographyReleaseItem copyWith({bool? isSaved}) {
    return DiscographyReleaseItem(
      album: album,
      releaseType: releaseType,
      trackCount: trackCount,
      isSaved: isSaved ?? this.isSaved,
    );
  }

  factory DiscographyReleaseItem.fromMap(Map<String, dynamic> map) {
    final album = AlbumModel.fromMap(map);
    final rawType = (map['releaseType'] as String?)?.trim().toLowerCase();
    final inferred = (rawType != null && rawType.isNotEmpty)
        ? rawType
        : (album.trackIds.length >= 7
              ? 'album'
              : (album.trackIds.length >= 2 ? 'ep' : 'single'));
    return DiscographyReleaseItem(
      album: album,
      releaseType: inferred,
      trackCount: (map['trackCount'] as num?)?.toInt() ?? album.trackIds.length,
      isSaved: map['isSaved'] as bool? ?? false,
    );
  }
}

/// Category counts returned by `GET /api/v1/artists/<id>/discography`.
class DiscographyCounts {
  const DiscographyCounts({
    this.all = 0,
    this.albums = 0,
    this.singlesEps = 0,
    this.compilations = 0,
    this.totalTracks = 0,
  });

  final int all;
  final int albums;
  final int singlesEps;
  final int compilations;
  final int totalTracks;

  factory DiscographyCounts.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const DiscographyCounts();
    return DiscographyCounts(
      all: (map['all'] as num?)?.toInt() ?? 0,
      albums: (map['albums'] as num?)?.toInt() ?? 0,
      singlesEps: (map['singlesEps'] as num?)?.toInt() ?? 0,
      compilations: (map['compilations'] as num?)?.toInt() ?? 0,
      totalTracks: (map['totalTracks'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Chronological year era summary derived strictly from real artist releases.
class DiscographyEraSummary {
  const DiscographyEraSummary({
    required this.year,
    required this.releaseCount,
    required this.primaryGenre,
  });

  final int year;
  final int releaseCount;
  final String primaryGenre;

  factory DiscographyEraSummary.fromMap(Map<String, dynamic> map) {
    return DiscographyEraSummary(
      year: (map['year'] as num?)?.toInt() ?? 0,
      releaseCount: (map['releaseCount'] as num?)?.toInt() ?? 0,
      primaryGenre: map['primaryGenre'] as String? ?? 'Catalog Release',
    );
  }
}

/// Pagination metadata returned by `GET /api/v1/artists/<id>/discography`.
class DiscographyPagination {
  const DiscographyPagination({
    this.page = 1,
    this.limit = 20,
    this.totalItems = 0,
    this.totalPages = 1,
    this.hasMore = false,
  });

  final int page;
  final int limit;
  final int totalItems;
  final int totalPages;
  final bool hasMore;

  factory DiscographyPagination.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const DiscographyPagination();
    return DiscographyPagination(
      page: (map['page'] as num?)?.toInt() ?? 1,
      limit: (map['limit'] as num?)?.toInt() ?? 20,
      totalItems: (map['totalItems'] as num?)?.toInt() ?? 0,
      totalPages: (map['totalPages'] as num?)?.toInt() ?? 1,
      hasMore: map['hasMore'] as bool? ?? false,
    );
  }
}

/// Full artist discography response payload parsed from
/// `GET /api/v1/artists/<artistId>/discography`.
class ArtistDiscographyPayload {
  const ArtistDiscographyPayload({
    required this.artist,
    this.activeFilter = 'all',
    this.activeSort = 'latest',
    this.query,
    this.counts = const DiscographyCounts(),
    this.eras = const <DiscographyEraSummary>[],
    this.pagination = const DiscographyPagination(),
    this.releases = const <DiscographyReleaseItem>[],
  });

  final ArtistModel artist;
  final String activeFilter;
  final String activeSort;
  final String? query;
  final DiscographyCounts counts;
  final List<DiscographyEraSummary> eras;
  final DiscographyPagination pagination;
  final List<DiscographyReleaseItem> releases;

  bool get isCatalogEmpty => counts.all == 0;

  bool get isFilteredEmpty => releases.isEmpty && counts.all > 0;

  ArtistDiscographyPayload copyWith({
    List<DiscographyReleaseItem>? releases,
    DiscographyPagination? pagination,
  }) {
    return ArtistDiscographyPayload(
      artist: artist,
      activeFilter: activeFilter,
      activeSort: activeSort,
      query: query,
      counts: counts,
      eras: eras,
      pagination: pagination ?? this.pagination,
      releases: releases ?? this.releases,
    );
  }

  factory ArtistDiscographyPayload.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final artistMap = data['artist'] is Map<String, dynamic>
        ? data['artist'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final rawReleases = data['releases'] as Iterable? ?? const <dynamic>[];
    final releases = rawReleases
        .whereType<Map<String, dynamic>>()
        .map(DiscographyReleaseItem.fromMap)
        .toList(growable: false);
    final rawEras = data['eras'] as Iterable? ?? const <dynamic>[];
    final eras = rawEras
        .whereType<Map<String, dynamic>>()
        .map(DiscographyEraSummary.fromMap)
        .where((e) => e.year > 0)
        .toList(growable: false);

    return ArtistDiscographyPayload(
      artist: ArtistModel.fromMap(artistMap),
      activeFilter: data['activeFilter'] as String? ?? 'all',
      activeSort: data['activeSort'] as String? ?? 'latest',
      query: data['query'] as String?,
      counts: DiscographyCounts.fromMap(
        data['counts'] as Map<String, dynamic>?,
      ),
      eras: eras,
      pagination: DiscographyPagination.fromMap(
        data['pagination'] as Map<String, dynamic>?,
      ),
      releases: releases,
    );
  }
}
