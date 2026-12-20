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
    this.licenseUrl,
    this.shareUrl,
    this.source = 'jamendo',
  });

  final String id;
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
  final String? licenseUrl;
  final String? shareUrl;
  final String source;

  /// True only when Jamendo's `musicinfo.lang` explicitly reports Pashto (`ps`).
  bool get isVerifiedPashto => language?.trim().toLowerCase() == 'ps';

  bool get isPlayable {
    final uri = Uri.tryParse(audioUrl.trim());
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

  /// Maps this Jamendo track into the unified [TrackModel] consumed by
  /// `PlayerProvider`, `QueueProvider`, `MiniPlayer`, and `FullPlayerScreen`.
  TrackModel toTrackModel() {
    return TrackModel(
      id: 'jamendo_$id',
      title: name,
      artistId: artistId ?? '',
      artistName: artistName,
      albumId: albumId,
      albumTitle: albumName,
      audioUrl: audioUrl,
      artworkUrl: albumImage,
      durationSeconds: durationSeconds,
      sourceType: AudioSourceType.jamendo,
    );
  }

  factory OnlineTrackModel.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'];
    final genres = rawGenres is List
        ? rawGenres.whereType<String>().where((g) => g.trim().isNotEmpty).toList(growable: false)
        : const <String>[];
    return OnlineTrackModel(
      id: (map['id'] ?? '').toString().trim(),
      name: (map['name'] ?? map['title'] ?? 'Untitled Track').toString().trim(),
      artistId: (map['artistId'] as String?)?.trim(),
      artistName: (map['artistName'] ?? 'Unknown Artist').toString().trim(),
      albumId: (map['albumId'] as String?)?.trim(),
      albumName: (map['albumName'] as String?)?.trim(),
      albumImage: (map['albumImage'] ?? map['artworkUrl'])?.toString().trim(),
      audioUrl: (map['audioUrl'] ?? '').toString().trim(),
      durationSeconds: (map['durationSeconds'] ?? map['duration'] as num?)?.toInt() ?? 0,
      genre: (map['genre'] as String?)?.trim() ?? (genres.isNotEmpty ? genres.first : null),
      genres: genres,
      language: (map['language'] as String?)?.trim().toLowerCase(),
      releaseDate: (map['releaseDate'] as String?)?.trim(),
      audioDownloadAllowed: map['audioDownloadAllowed'] as bool? ?? false,
      licenseUrl: (map['licenseUrl'] as String?)?.trim(),
      shareUrl: (map['shareUrl'] as String?)?.trim(),
      source: (map['source'] as String?)?.trim() ?? 'jamendo',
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
