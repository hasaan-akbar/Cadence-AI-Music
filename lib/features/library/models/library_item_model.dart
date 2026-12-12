import '../../album/models/album_model.dart';
import '../../music_player/models/track_model.dart';

/// Represents a saved item in the user's personal music library
/// (`GET /api/v1/library`, SRS FR-LIB-01..04).
class LibraryItemModel {
  const LibraryItemModel({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.category,
    this.artworkUrl,
    this.savedAt,
    this.artistId = '',
    this.artistName = '',
    this.albumId,
    this.albumTitle,
    this.audioUrl = '',
    this.durationSeconds = 0,
    this.trackCount = 0,
    this.totalDurationSeconds = 0,
    this.bpm,
    this.releaseYear,
    this.isAiSynthesized = false,
    this.isAiGenerated = false,
    this.isLiked = false,
    this.visibility = 'private',
    this.genres = const <String>[],
  });

  final String id;
  final String title;
  final String subtitle;

  /// One of `playlist`, `song`, `ai_synthesis`, `album`, `artist`, `recent`.
  final String category;
  final String? artworkUrl;
  final DateTime? savedAt;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;
  final String audioUrl;
  final int durationSeconds;
  final int trackCount;
  final int totalDurationSeconds;
  final int? bpm;
  final int? releaseYear;
  final bool isAiSynthesized;
  final bool isAiGenerated;
  final bool isLiked;
  final String visibility;
  final List<String> genres;

  bool get isPlayableTrack =>
      category == 'song' || category == 'ai_synthesis' || category == 'recent';

  /// Artist display label, preferring explicit `artistName` over `subtitle`.
  String get displayArtist => artistName.isNotEmpty ? artistName : subtitle;

  String get formattedDuration {
    final secs = durationSeconds > 0 ? durationSeconds : totalDurationSeconds;
    if (secs <= 0) return '';
    final hours = secs ~/ 3600;
    final mins = (secs % 3600) ~/ 60;
    final rem = secs % 60;
    if (hours > 0) return '${hours}h ${mins}m';
    if (category == 'playlist') return '${mins}m';
    return '$mins:${rem.toString().padLeft(2, '0')}';
  }

  LibraryItemModel copyWith({bool? isLiked}) {
    return LibraryItemModel(
      id: id,
      title: title,
      subtitle: subtitle,
      category: category,
      artworkUrl: artworkUrl,
      savedAt: savedAt,
      artistId: artistId,
      artistName: artistName,
      albumId: albumId,
      albumTitle: albumTitle,
      audioUrl: audioUrl,
      durationSeconds: durationSeconds,
      trackCount: trackCount,
      totalDurationSeconds: totalDurationSeconds,
      bpm: bpm,
      releaseYear: releaseYear,
      isAiSynthesized: isAiSynthesized,
      isAiGenerated: isAiGenerated,
      isLiked: isLiked ?? this.isLiked,
      visibility: visibility,
      genres: genres,
    );
  }

  TrackModel toTrackModel() {
    final resolvedArtist = displayArtist;
    return TrackModel(
      id: id,
      title: title,
      artistId: artistId,
      artistName: resolvedArtist.isNotEmpty ? resolvedArtist : 'Cadence Artist',
      albumId: albumId,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
    );
  }

  /// Projects an album library entry into the canonical [AlbumModel].
  AlbumModel toAlbumModel() {
    return AlbumModel(
      id: id,
      title: title,
      artistId: artistId,
      artistName: displayArtist.isNotEmpty ? displayArtist : 'Cadence Artist',
      coverUrl: artworkUrl,
      releaseYear: releaseYear,
    );
  }

  factory LibraryItemModel.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    final rawSubtitle =
        (map['subtitle'] as String?) ??
        (map['artistName'] as String?) ??
        (map['description'] as String?) ??
        '';
    return LibraryItemModel(
      id: map['id'] as String? ?? '',
      title: (map['title'] as String?) ?? (map['name'] as String? ?? ''),
      subtitle: rawSubtitle,
      category: map['category'] as String? ?? 'song',
      artworkUrl:
          (map['artworkUrl'] as String?) ?? (map['imageUrl'] as String?),
      savedAt: DateTime.tryParse(map['savedAt'] as String? ?? ''),
      artistId: map['artistId'] as String? ?? '',
      artistName: map['artistName'] as String? ?? '',
      albumId: map['albumId'] as String?,
      albumTitle: map['albumTitle'] as String?,
      audioUrl: map['audioUrl'] as String? ?? '',
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      trackCount: (map['trackCount'] as num?)?.toInt() ?? 0,
      totalDurationSeconds: (map['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      bpm: (map['bpm'] as num?)?.toInt(),
      releaseYear: (map['releaseYear'] as num?)?.toInt(),
      isAiSynthesized: map['isAiSynthesized'] as bool? ?? false,
      isAiGenerated: map['isAiGenerated'] as bool? ?? false,
      isLiked: map['isLiked'] as bool? ?? false,
      visibility: map['visibility'] as String? ?? 'private',
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'subtitle': subtitle,
      'category': category,
      'artworkUrl': artworkUrl,
      'savedAt': savedAt?.toIso8601String(),
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'audioUrl': audioUrl,
      'durationSeconds': durationSeconds,
      'trackCount': trackCount,
      'totalDurationSeconds': totalDurationSeconds,
      'bpm': bpm,
      'releaseYear': releaseYear,
      'isAiSynthesized': isAiSynthesized,
      'isAiGenerated': isAiGenerated,
      'isLiked': isLiked,
      'visibility': visibility,
      'genres': genres,
    };
  }
}

/// Real per-category counts returned by `GET /api/v1/library`.
class LibraryCountsModel {
  const LibraryCountsModel({
    this.playlists = 0,
    this.likedTracks = 0,
    this.aiSyntheses = 0,
    this.savedAlbums = 0,
    this.followedArtists = 0,
    this.recentActivity = 0,
    this.downloads = 0,
    this.totalSaved = 0,
  });

  final int playlists;
  final int likedTracks;
  final int aiSyntheses;
  final int savedAlbums;
  final int followedArtists;
  final int recentActivity;
  final int downloads;
  final int totalSaved;

  factory LibraryCountsModel.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const LibraryCountsModel();
    return LibraryCountsModel(
      playlists: (map['playlists'] as num?)?.toInt() ?? 0,
      likedTracks: (map['likedTracks'] as num?)?.toInt() ?? 0,
      aiSyntheses: (map['aiSyntheses'] as num?)?.toInt() ?? 0,
      savedAlbums: (map['savedAlbums'] as num?)?.toInt() ?? 0,
      followedArtists: (map['followedArtists'] as num?)?.toInt() ?? 0,
      recentActivity: (map['recentActivity'] as num?)?.toInt() ?? 0,
      downloads: (map['downloads'] as num?)?.toInt() ?? 0,
      totalSaved: (map['totalSaved'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Full personal library payload parsed from `GET /api/v1/library`.
class LibraryOverviewPayload {
  const LibraryOverviewPayload({
    this.activeTab = 'all',
    this.activeSort = 'recent',
    this.query,
    this.counts = const LibraryCountsModel(),
    this.items = const <LibraryItemModel>[],
    this.playlists = const <LibraryItemModel>[],
    this.likedTracks = const <LibraryItemModel>[],
    this.aiSyntheses = const <LibraryItemModel>[],
    this.savedAlbums = const <LibraryItemModel>[],
    this.followedArtists = const <LibraryItemModel>[],
    this.recentActivity = const <LibraryItemModel>[],
  });

  final String activeTab;
  final String activeSort;
  final String? query;
  final LibraryCountsModel counts;
  final List<LibraryItemModel> items;
  final List<LibraryItemModel> playlists;
  final List<LibraryItemModel> likedTracks;
  final List<LibraryItemModel> aiSyntheses;
  final List<LibraryItemModel> savedAlbums;
  final List<LibraryItemModel> followedArtists;
  final List<LibraryItemModel> recentActivity;

  bool get isCompletelyEmpty =>
      counts.totalSaved == 0 && counts.recentActivity == 0;

  factory LibraryOverviewPayload.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;

    List<LibraryItemModel> parseList(String key) {
      final raw = data[key] as Iterable? ?? const <dynamic>[];
      return raw
          .whereType<Map<String, dynamic>>()
          .map(LibraryItemModel.fromMap)
          .toList(growable: false);
    }

    return LibraryOverviewPayload(
      activeTab: data['activeTab'] as String? ?? 'all',
      activeSort: data['activeSort'] as String? ?? 'recent',
      query: data['query'] as String?,
      counts: LibraryCountsModel.fromMap(
        data['counts'] as Map<String, dynamic>?,
      ),
      items: parseList('items'),
      playlists: parseList('playlists'),
      likedTracks: parseList('likedTracks'),
      aiSyntheses: parseList('aiSyntheses'),
      savedAlbums: parseList('savedAlbums'),
      followedArtists: parseList('followedArtists'),
      recentActivity: parseList('recentActivity'),
    );
  }
}

/// Structured payload returned by `GET /api/v1/library/liked` (SRS Screen 21,
/// FR-LIB-01, FR-LIB-02).
class LikedSongsPayload {
  const LikedSongsPayload({
    this.activeSort = 'recent',
    this.activeFilter = 'all',
    this.activeGenre,
    this.query,
    this.totalCount = 0,
    this.filteredCount = 0,
    this.totalDurationSeconds = 0,
    this.filteredDurationSeconds = 0,
    this.aiCount = 0,
    this.topGenres = const <String>[],
    this.availableGenres = const <String>[],
    this.tracks = const <LibraryItemModel>[],
  });

  final String activeSort;
  final String activeFilter;
  final String? activeGenre;
  final String? query;
  final int totalCount;
  final int filteredCount;
  final int totalDurationSeconds;
  final int filteredDurationSeconds;
  final int aiCount;
  final List<String> topGenres;
  final List<String> availableGenres;
  final List<LibraryItemModel> tracks;

  bool get isVaultEmpty => totalCount == 0;

  bool get isFilteredEmpty => tracks.isEmpty && totalCount > 0;

  /// Human-readable sum of known durations for liked tracks (SRS §8.1).
  String get formattedTotalDuration {
    if (totalDurationSeconds <= 0) return '';
    final hours = totalDurationSeconds ~/ 3600;
    final mins = (totalDurationSeconds % 3600) ~/ 60;
    final secs = totalDurationSeconds % 60;
    if (hours > 0) {
      return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
    }
    if (mins > 0) {
      return '${mins}m';
    }
    return '${secs}s';
  }

  LikedSongsPayload copyWith({
    String? activeSort,
    String? activeFilter,
    String? activeGenre,
    bool clearActiveGenre = false,
    String? query,
    int? totalCount,
    int? filteredCount,
    int? totalDurationSeconds,
    int? filteredDurationSeconds,
    int? aiCount,
    List<String>? topGenres,
    List<String>? availableGenres,
    List<LibraryItemModel>? tracks,
  }) {
    return LikedSongsPayload(
      activeSort: activeSort ?? this.activeSort,
      activeFilter: activeFilter ?? this.activeFilter,
      activeGenre: clearActiveGenre ? null : (activeGenre ?? this.activeGenre),
      query: query ?? this.query,
      totalCount: totalCount ?? this.totalCount,
      filteredCount: filteredCount ?? this.filteredCount,
      totalDurationSeconds: totalDurationSeconds ?? this.totalDurationSeconds,
      filteredDurationSeconds:
          filteredDurationSeconds ?? this.filteredDurationSeconds,
      aiCount: aiCount ?? this.aiCount,
      topGenres: topGenres ?? this.topGenres,
      availableGenres: availableGenres ?? this.availableGenres,
      tracks: tracks ?? this.tracks,
    );
  }

  factory LikedSongsPayload.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;

    final rawTracks = data['tracks'] as Iterable? ?? const <dynamic>[];
    final tracks = rawTracks
        .whereType<Map<String, dynamic>>()
        .map(LibraryItemModel.fromMap)
        .toList(growable: false);

    List<String> parseStrings(String key) {
      final raw = data[key] as Iterable? ?? const <dynamic>[];
      return raw.whereType<String>().toList(growable: false);
    }

    return LikedSongsPayload(
      activeSort: data['activeSort'] as String? ?? 'recent',
      activeFilter: data['activeFilter'] as String? ?? 'all',
      activeGenre: data['activeGenre'] as String?,
      query: data['query'] as String?,
      totalCount: (data['totalCount'] as num?)?.toInt() ?? tracks.length,
      filteredCount: (data['filteredCount'] as num?)?.toInt() ?? tracks.length,
      totalDurationSeconds:
          (data['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      filteredDurationSeconds:
          (data['filteredDurationSeconds'] as num?)?.toInt() ?? 0,
      aiCount: (data['aiCount'] as num?)?.toInt() ?? 0,
      topGenres: parseStrings('topGenres'),
      availableGenres: parseStrings('availableGenres'),
      tracks: tracks,
    );
  }
}

/// Pairs the canonical [AlbumModel] with user-library metadata (`savedAt`,
/// `genres`, `trackCount`, and [LibraryItemModel]) returned by
/// `GET /api/v1/library/albums`.
class SavedAlbumEntry {
  const SavedAlbumEntry({
    required this.album,
    required this.libraryItem,
    this.savedAt,
    this.genres = const <String>[],
    this.trackCount = 0,
  });

  final AlbumModel album;
  final LibraryItemModel libraryItem;
  final DateTime? savedAt;
  final List<String> genres;
  final int trackCount;

  int get resolvedTrackCount =>
      trackCount > 0 ? trackCount : album.trackIds.length;

  factory SavedAlbumEntry.fromMap(Map<String, dynamic> map) {
    final album = AlbumModel.fromMap(map);
    final libraryItem = LibraryItemModel.fromMap(<String, dynamic>{
      ...map,
      'category': 'album',
    });
    final rawGenres = map['genres'] as Iterable? ?? const <dynamic>[];
    final parsedCount =
        (map['trackCount'] as num?)?.toInt() ?? album.trackIds.length;
    return SavedAlbumEntry(
      album: album,
      libraryItem: libraryItem,
      savedAt: DateTime.tryParse(map['savedAt'] as String? ?? ''),
      genres: rawGenres.whereType<String>().toList(growable: false),
      trackCount: parsedCount,
    );
  }
}

/// Structured payload returned by `GET /api/v1/library/albums`
/// (SRS FR-LIB-01, FR-ALB-01).
class SavedAlbumsPayload {
  const SavedAlbumsPayload({
    this.activeSort = 'recent',
    this.activeGenre,
    this.query,
    this.totalCount = 0,
    this.filteredCount = 0,
    this.totalTracks = 0,
    this.availableGenres = const <String>[],
    this.albums = const <SavedAlbumEntry>[],
  });

  final String activeSort;
  final String? activeGenre;
  final String? query;
  final int totalCount;
  final int filteredCount;
  final int totalTracks;
  final List<String> availableGenres;
  final List<SavedAlbumEntry> albums;

  bool get isVaultEmpty => totalCount == 0;

  bool get isFilteredEmpty => albums.isEmpty && totalCount > 0;

  SavedAlbumsPayload copyWith({
    String? activeSort,
    String? activeGenre,
    bool clearActiveGenre = false,
    String? query,
    int? totalCount,
    int? filteredCount,
    int? totalTracks,
    List<String>? availableGenres,
    List<SavedAlbumEntry>? albums,
  }) {
    return SavedAlbumsPayload(
      activeSort: activeSort ?? this.activeSort,
      activeGenre: clearActiveGenre ? null : (activeGenre ?? this.activeGenre),
      query: query ?? this.query,
      totalCount: totalCount ?? this.totalCount,
      filteredCount: filteredCount ?? this.filteredCount,
      totalTracks: totalTracks ?? this.totalTracks,
      availableGenres: availableGenres ?? this.availableGenres,
      albums: albums ?? this.albums,
    );
  }

  factory SavedAlbumsPayload.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final rawAlbums = data['albums'] as Iterable? ?? const <dynamic>[];
    final albums = rawAlbums
        .whereType<Map<String, dynamic>>()
        .map(SavedAlbumEntry.fromMap)
        .toList(growable: false);
    final rawGenres = data['availableGenres'] as Iterable? ?? const <dynamic>[];

    return SavedAlbumsPayload(
      activeSort: data['activeSort'] as String? ?? 'recent',
      activeGenre: data['activeGenre'] as String?,
      query: data['query'] as String?,
      totalCount: (data['totalCount'] as num?)?.toInt() ?? albums.length,
      filteredCount: (data['filteredCount'] as num?)?.toInt() ?? albums.length,
      totalTracks: (data['totalTracks'] as num?)?.toInt() ?? 0,
      availableGenres: rawGenres.whereType<String>().toList(growable: false),
      albums: albums,
    );
  }
}
