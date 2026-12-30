import '../../../shared/enums/audio_source_type.dart';
import '../../music_player/models/track_model.dart';

/// Represents an online Jamendo track returned by the Cadence AI Dart backend
/// (`/api/v1/music/online/*`).
class OnlineTrackModel {
  const OnlineTrackModel({
    required this.id,
    required this.name,
    required this.artistName,
    required this.audioUrl,
    this.sourceTrackId,
    this.artistId,
    this.albumId,
    this.albumName,
    this.albumImage,
    this.durationSeconds = 0,
    this.genre,
    this.genres = const <String>[],
    this.language,
    this.releaseDate,
    this.audioDownloadAllowed = false,
    this.licenseName,
    this.licenseUrl,
    this.shareUrl,
    this.attributionText,
    this.source = 'jamendo',
  });

  final String id;
  final String? sourceTrackId;
  final String name;
  final String? artistId;
  final String artistName;
  final String? albumId;
  final String? albumName;
  final String? albumImage;
  final String audioUrl;
  final int durationSeconds;
  final String? genre;
  final List<String> genres;
  final String? language;
  final String? releaseDate;
  final bool audioDownloadAllowed;
  final String? licenseName;
  final String? licenseUrl;
  final String? shareUrl;
  final String? attributionText;
  final String source;

  /// Canonical provider-specific track identifier (defaults to [id]).
  String get effectiveSourceTrackId =>
      (sourceTrackId != null && sourceTrackId!.trim().isNotEmpty)
      ? sourceTrackId!.trim()
      : id;

  /// True only when Jamendo's `musicinfo.lang` explicitly reports Pashto (`ps`).
  bool get isVerifiedPashto => language?.trim().toLowerCase() == 'ps';

  bool get isAudius => source.trim().toLowerCase() == 'audius';
  bool get isJamendo => source.trim().toLowerCase() == 'jamendo';

  /// Canonical prefixed track ID used by `PlayerProvider`, favorites, and
  /// playlists (e.g. `jamendo_<id>` or `audius_<id>`).
  String get canonicalTrackId => isAudius ? 'audius_$id' : 'jamendo_$id';

  bool get isPlayable {
    final trimmed = audioUrl.trim();
    if (trimmed.isEmpty) return false;
    // Relative backend stream proxy path (e.g. `/api/v1/music/online/audius/tracks/<id>/stream`).
    if (trimmed.startsWith('/api/')) return true;
    final uri = Uri.tryParse(trimmed);
    return uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  String get formattedDuration {
    if (durationSeconds <= 0) return '--:--';
    final m = durationSeconds ~/ 60;
    final s = durationSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  /// Derives a Creative Commons license identifier (e.g. `CC BY-NC-SA 3.0`)
  /// strictly from a validated `creativecommons.org/licenses/...` URL.
  /// Returns `null` when absent or unrecognized — never fabricates a license.
  static String? deriveLicenseName(String? rawUrl) {
    final safe = _cleanHttpUrl(rawUrl);
    if (safe == null) return null;
    final uri = Uri.tryParse(safe);
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host != 'creativecommons.org' && !host.endsWith('.creativecommons.org')) {
      return null;
    }
    final segments = uri.pathSegments
        .map((s) => s.trim().toLowerCase())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    if (segments.length >= 2 &&
        segments[0] == 'publicdomain' &&
        segments[1] == 'zero') {
      final ver = segments.length >= 3 ? segments[2] : '';
      return ver.isNotEmpty ? 'CC0 $ver' : 'CC0';
    }
    if (segments.length >= 2 && segments[0] == 'licenses') {
      final code = segments[1].toUpperCase();
      if (!RegExp(r'^[A-Z0-9\-]+$').hasMatch(code)) return null;
      final version =
          segments.length >= 3 &&
              RegExp(r'^\d+(\.\d+)?$').hasMatch(segments[2])
          ? ' ${segments[2]}'
          : '';
      return 'CC $code$version';
    }
    return null;
  }

  /// Maps this online track (Jamendo or Audius) into the unified [TrackModel]
  /// consumed by `PlayerProvider`, `QueueProvider`, `MiniPlayer`, and
  /// `FullPlayerScreen`, preserving source identity, genre, release date, and
  /// licensing metadata.
  TrackModel toTrackModel() {
    final resolvedLicenseName = licenseName ?? deriveLicenseName(licenseUrl);
    return TrackModel(
      id: canonicalTrackId,
      title: name,
      artistId: artistId ?? '',
      artistName: artistName,
      albumId: albumId,
      albumTitle: albumName,
      audioUrl: audioUrl,
      artworkUrl: albumImage,
      durationSeconds: durationSeconds,
      sourceType: AudioSourceType.fromCode(source),
      sourceTrackId: effectiveSourceTrackId,
      genre: genre ?? (genres.isNotEmpty ? genres.first : null),
      releaseDate: releaseDate,
      licenseName: resolvedLicenseName,
      licenseUrl: licenseUrl,
      shareUrl: shareUrl,
      attributionText: attributionText,
    );
  }

  static String? _cleanOptional(Object? raw) {
    if (raw == null) return null;
    final text = raw
        .toString()
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isEmpty) return null;
    final lower = text.toLowerCase();
    if (lower == 'null' || lower == 'undefined' || lower == 'n/a') return null;
    return text;
  }

  static String? _cleanHttpUrl(Object? raw) {
    final text = _cleanOptional(raw);
    if (text == null) return null;
    final uri = Uri.tryParse(text);
    if (uri == null || !uri.hasScheme || uri.host.trim().isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return null;
    return uri.toString();
  }

  factory OnlineTrackModel.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    final genres = rawGenres is List
        ? rawGenres
              .whereType<String>()
              .map(_cleanOptional)
              .whereType<String>()
              .toList(growable: false)
        : const <String>[];
    final id = _cleanOptional(map['id']) ?? '';
    final safeLicenseUrl = _cleanHttpUrl(map['licenseUrl']);
    final resolvedLicenseName =
        _cleanOptional(map['licenseName']) ?? deriveLicenseName(safeLicenseUrl);
    final rawDuration = map['durationSeconds'] ?? map['duration'];
    final parsedDuration = rawDuration is num
        ? rawDuration.toInt()
        : (int.tryParse(rawDuration?.toString() ?? '') ?? 0);

    return OnlineTrackModel(
      id: id,
      sourceTrackId: _cleanOptional(map['sourceTrackId']) ??
          (id.isNotEmpty ? id : null),
      name: _cleanOptional(map['name'] ?? map['title']) ?? 'Untitled Track',
      artistId: _cleanOptional(map['artistId']),
      artistName: _cleanOptional(map['artistName']) ?? 'Unknown Artist',
      albumId: _cleanOptional(map['albumId']),
      albumName: _cleanOptional(map['albumName'] ?? map['albumTitle']),
      albumImage: _cleanHttpUrl(map['albumImage'] ?? map['artworkUrl']),
      audioUrl: _cleanOptional(map['audioUrl']) ?? '',
      durationSeconds: parsedDuration < 0 ? 0 : parsedDuration,
      genre: _cleanOptional(map['genre']) ??
          (genres.isNotEmpty ? genres.first : null),
      genres: genres,
      language: _cleanOptional(map['language'])?.toLowerCase(),
      releaseDate: _cleanOptional(map['releaseDate']),
      audioDownloadAllowed: map['audioDownloadAllowed'] as bool? ?? false,
      licenseName: resolvedLicenseName,
      licenseUrl: safeLicenseUrl,
      shareUrl: _cleanHttpUrl(map['shareUrl']),
      attributionText: _cleanOptional(map['attributionText']),
      source: _cleanOptional(map['source'])?.toLowerCase() ?? 'jamendo',
    );
  }
}

/// Real Jamendo genre tag returned by `GET /api/v1/music/online/genres`.
class OnlineGenreModel {
  const OnlineGenreModel({
    required this.id,
    required this.name,
    required this.trackCount,
    this.sampleArtworkUrl,
  });

  final String id;
  final String name;
  final int trackCount;
  final String? sampleArtworkUrl;

  factory OnlineGenreModel.fromMap(Map<String, dynamic> map) {
    return OnlineGenreModel(
      id: (map['id'] ?? '').toString().trim(),
      name: (map['name'] ?? '').toString().trim(),
      trackCount: (map['trackCount'] as num?)?.toInt() ?? 0,
      sampleArtworkUrl: (map['sampleArtworkUrl'] as String?)?.trim(),
    );
  }
}

/// Paginated track list payload returned by the online music backend endpoints.
class OnlineTrackPageResult {
  const OnlineTrackPageResult({
    this.tracks = const <OnlineTrackModel>[],
    this.limit = 20,
    this.offset = 0,
    this.hasMore = false,
  });

  final List<OnlineTrackModel> tracks;
  final int limit;
  final int offset;
  final bool hasMore;
}

/// Represents an online Jamendo artist returned by `/api/v1/music/online/artists`.
class OnlineArtistModel {
  const OnlineArtistModel({
    required this.id,
    required this.name,
    this.image,
    this.joinDate,
    this.website,
    this.shareUrl,
    this.source = 'jamendo',
  });

  final String id;
  final String name;
  final String? image;
  final String? joinDate;
  final String? website;
  final String? shareUrl;
  final String source;

  factory OnlineArtistModel.fromMap(Map<String, dynamic> map) {
    return OnlineArtistModel(
      id: OnlineTrackModel._cleanOptional(map['id']) ?? '',
      name: OnlineTrackModel._cleanOptional(map['name']) ?? 'Unknown Artist',
      image: OnlineTrackModel._cleanHttpUrl(map['image']),
      joinDate: OnlineTrackModel._cleanOptional(map['joinDate']),
      website: OnlineTrackModel._cleanHttpUrl(map['website']),
      shareUrl: OnlineTrackModel._cleanHttpUrl(map['shareUrl']),
      source:
          OnlineTrackModel._cleanOptional(map['source'])?.toLowerCase() ??
          'jamendo',
    );
  }
}

/// Paginated artist list payload returned by `/api/v1/music/online/artists`.
class OnlineArtistPageResult {
  const OnlineArtistPageResult({
    this.artists = const <OnlineArtistModel>[],
    this.limit = 20,
    this.offset = 0,
    this.hasMore = false,
  });

  final List<OnlineArtistModel> artists;
  final int limit;
  final int offset;
  final bool hasMore;
}

/// Represents an online Jamendo album returned by `/api/v1/music/online/albums`.
class OnlineAlbumModel {
  const OnlineAlbumModel({
    required this.id,
    required this.name,
    required this.artistName,
    this.artistId,
    this.releaseDate,
    this.image,
    this.shareUrl,
    this.source = 'jamendo',
  });

  final String id;
  final String name;
  final String? artistId;
  final String artistName;
  final String? releaseDate;
  final String? image;
  final String? shareUrl;
  final String source;

  factory OnlineAlbumModel.fromMap(Map<String, dynamic> map) {
    return OnlineAlbumModel(
      id: OnlineTrackModel._cleanOptional(map['id']) ?? '',
      name: OnlineTrackModel._cleanOptional(map['name']) ?? 'Untitled Album',
      artistId: OnlineTrackModel._cleanOptional(map['artistId']),
      artistName:
          OnlineTrackModel._cleanOptional(map['artistName']) ?? 'Unknown Artist',
      releaseDate: OnlineTrackModel._cleanOptional(map['releaseDate']),
      image: OnlineTrackModel._cleanHttpUrl(map['image']),
      shareUrl: OnlineTrackModel._cleanHttpUrl(map['shareUrl']),
      source:
          OnlineTrackModel._cleanOptional(map['source'])?.toLowerCase() ??
          'jamendo',
    );
  }
}

/// Paginated album list payload returned by `/api/v1/music/online/albums`.
class OnlineAlbumPageResult {
  const OnlineAlbumPageResult({
    this.albums = const <OnlineAlbumModel>[],
    this.limit = 20,
    this.offset = 0,
    this.hasMore = false,
  });

  final List<OnlineAlbumModel> albums;
  final int limit;
  final int offset;
  final bool hasMore;
}

/// Represents an online playlist returned by `/api/v1/music/online/audius/playlists/*`.
class OnlinePlaylistModel {
  const OnlinePlaylistModel({
    required this.id,
    required this.name,
    required this.creatorName,
    this.creatorId,
    this.description,
    this.image,
    this.trackCount = 0,
    this.isAlbum = false,
    this.releaseDate,
    this.shareUrl,
    this.source = 'audius',
  });

  final String id;
  final String name;
  final String? creatorId;
  final String creatorName;
  final String? description;
  final String? image;
  final int trackCount;
  final bool isAlbum;
  final String? releaseDate;
  final String? shareUrl;
  final String source;

  factory OnlinePlaylistModel.fromMap(Map<String, dynamic> map) {
    return OnlinePlaylistModel(
      id: OnlineTrackModel._cleanOptional(map['id']) ?? '',
      name:
          OnlineTrackModel._cleanOptional(map['name']) ?? 'Untitled Playlist',
      creatorId: OnlineTrackModel._cleanOptional(map['creatorId']),
      creatorName:
          OnlineTrackModel._cleanOptional(map['creatorName']) ??
          'Unknown Creator',
      description: OnlineTrackModel._cleanOptional(map['description']),
      image: OnlineTrackModel._cleanHttpUrl(map['image']),
      trackCount: (map['trackCount'] as num?)?.toInt() ?? 0,
      isAlbum: map['isAlbum'] as bool? ?? false,
      releaseDate: OnlineTrackModel._cleanOptional(map['releaseDate']),
      shareUrl: OnlineTrackModel._cleanHttpUrl(map['shareUrl']),
      source:
          OnlineTrackModel._cleanOptional(map['source'])?.toLowerCase() ??
          'audius',
    );
  }
}

/// Paginated playlist list payload returned by `/api/v1/music/online/audius/playlists/search`.
class OnlinePlaylistPageResult {
  const OnlinePlaylistPageResult({
    this.playlists = const <OnlinePlaylistModel>[],
    this.limit = 20,
    this.offset = 0,
    this.hasMore = false,
  });

  final List<OnlinePlaylistModel> playlists;
  final int limit;
  final int offset;
  final bool hasMore;
}
