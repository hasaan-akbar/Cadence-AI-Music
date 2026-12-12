import '../../music_player/models/track_model.dart';

/// Represents a music album or single release (SRS FR-ALB-01).
class AlbumModel {
  const AlbumModel({
    required this.id,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.coverUrl,
    this.releaseYear,
    this.releaseDate,
    this.description,
    this.producer,
    this.releaseType,
    this.genres = const <String>[],
    this.trackIds = const <String>[],
  });

  final String id;
  final String title;
  final String artistId;
  final String artistName;
  final String? coverUrl;
  final int? releaseYear;
  final String? releaseDate;
  final String? description;
  final String? producer;
  final String? releaseType;
  final List<String> genres;
  final List<String> trackIds;

  factory AlbumModel.fromMap(Map<String, dynamic> map) {
    final rawTrackIds = map['trackIds'] as Iterable? ?? const <dynamic>[];
    final rawGenres = map['genres'] as Iterable? ?? const <dynamic>[];
    return AlbumModel(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      artistId: map['artistId'] as String? ?? '',
      artistName:
          (map['artistName'] as String?) ?? (map['subtitle'] as String? ?? ''),
      coverUrl: (map['coverUrl'] as String?) ?? (map['artworkUrl'] as String?),
      releaseYear: (map['releaseYear'] as num?)?.toInt(),
      releaseDate: map['releaseDate'] as String?,
      description: map['description'] as String?,
      producer: map['producer'] as String?,
      releaseType: map['releaseType'] as String?,
      genres: rawGenres.whereType<String>().toList(growable: false),
      trackIds: rawTrackIds.whereType<String>().toList(growable: false),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'coverUrl': coverUrl,
      'releaseYear': releaseYear,
      if (releaseDate != null) 'releaseDate': releaseDate,
      if (description != null) 'description': description,
      if (producer != null) 'producer': producer,
      if (releaseType != null) 'releaseType': releaseType,
      'genres': genres,
      'trackIds': trackIds,
    };
  }
}

/// Artist summary returned alongside album details from `GET /api/v1/albums/<id>`.
class AlbumArtistInfo {
  const AlbumArtistInfo({
    required this.id,
    required this.name,
    this.bio,
    this.imageUrl,
    this.genres = const <String>[],
  });

  final String id;
  final String name;
  final String? bio;
  final String? imageUrl;
  final List<String> genres;

  factory AlbumArtistInfo.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['genres'] as Iterable? ?? const <dynamic>[];
    return AlbumArtistInfo(
      id: map['id'] as String? ?? '',
      name: map['name'] as String? ?? '',
      bio: map['bio'] as String?,
      imageUrl: map['imageUrl'] as String?,
      genres: rawGenres.whereType<String>().toList(growable: false),
    );
  }
}

/// Ordered album track item combining canonical [TrackModel] playback fields
/// with real catalog metadata and user `isLiked` status.
class AlbumTrackItem {
  const AlbumTrackItem({
    required this.trackNumber,
    required this.track,
    this.genres = const <String>[],
    this.bpm,
    this.isAiSynthesized = false,
    this.isLiked = false,
  });

  final int trackNumber;
  final TrackModel track;
  final List<String> genres;
  final int? bpm;
  final bool isAiSynthesized;
  final bool isLiked;

  String get formattedDuration {
    final secs = track.durationSeconds;
    if (secs <= 0) return '';
    final mins = secs ~/ 60;
    final rem = secs % 60;
    return '$mins:${rem.toString().padLeft(2, '0')}';
  }

  AlbumTrackItem copyWith({bool? isLiked}) {
    return AlbumTrackItem(
      trackNumber: trackNumber,
      track: track,
      genres: genres,
      bpm: bpm,
      isAiSynthesized: isAiSynthesized,
      isLiked: isLiked ?? this.isLiked,
    );
  }

  factory AlbumTrackItem.fromMap(Map<String, dynamic> map, {int index = 0}) {
    final rawGenres = map['genres'] as Iterable? ?? const <dynamic>[];
    return AlbumTrackItem(
      trackNumber: (map['trackNumber'] as num?)?.toInt() ?? (index + 1),
      track: TrackModel.fromMap(map),
      genres: rawGenres.whereType<String>().toList(growable: false),
      bpm: (map['bpm'] as num?)?.toInt(),
      isAiSynthesized: map['isAiSynthesized'] as bool? ?? false,
      isLiked: map['isLiked'] as bool? ?? false,
    );
  }
}

/// Full album details payload returned by `GET /api/v1/albums/<albumId>`.
class AlbumDetailsPayload {
  const AlbumDetailsPayload({
    required this.album,
    required this.artist,
    this.tracks = const <AlbumTrackItem>[],
    this.trackCount = 0,
    this.totalDurationSeconds = 0,
    this.aiSynthesizedCount = 0,
    this.isSaved = false,
  });

  final AlbumModel album;
  final AlbumArtistInfo artist;
  final List<AlbumTrackItem> tracks;
  final int trackCount;
  final int totalDurationSeconds;
  final int aiSynthesizedCount;
  final bool isSaved;

  /// Human-readable album duration summed strictly from known track durations.
  String get formattedTotalDuration {
    if (totalDurationSeconds <= 0) return '';
    final hours = totalDurationSeconds ~/ 3600;
    final mins = (totalDurationSeconds % 3600) ~/ 60;
    final secs = totalDurationSeconds % 60;
    if (hours > 0) {
      return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
    }
    if (mins > 0) {
      return '${mins}m ${secs.toString().padLeft(2, '0')}s';
    }
    return '${secs}s';
  }

  String get formattedClockDuration {
    if (totalDurationSeconds <= 0) return '';
    final hours = totalDurationSeconds ~/ 3600;
    final mins = (totalDurationSeconds % 3600) ~/ 60;
    final secs = totalDurationSeconds % 60;
    if (hours > 0) {
      return '$hours:${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  AlbumDetailsPayload copyWith({bool? isSaved, List<AlbumTrackItem>? tracks}) {
    return AlbumDetailsPayload(
      album: album,
      artist: artist,
      tracks: tracks ?? this.tracks,
      trackCount: trackCount,
      totalDurationSeconds: totalDurationSeconds,
      aiSynthesizedCount: aiSynthesizedCount,
      isSaved: isSaved ?? this.isSaved,
    );
  }

  factory AlbumDetailsPayload.fromResponse(Map<String, dynamic> response) {
    final data = response['data'] is Map<String, dynamic>
        ? response['data'] as Map<String, dynamic>
        : response;
    final albumMap = data['album'] is Map<String, dynamic>
        ? data['album'] as Map<String, dynamic>
        : data;
    final album = AlbumModel.fromMap(albumMap);

    final artistMap = data['artist'] is Map<String, dynamic>
        ? data['artist'] as Map<String, dynamic>
        : <String, dynamic>{
            'id': album.artistId,
            'name': album.artistName,
            'genres': album.genres,
          };
    final artist = AlbumArtistInfo.fromMap(artistMap);

    final rawTracks = data['tracks'] as Iterable? ?? const <dynamic>[];
    final tracks = <AlbumTrackItem>[];
    var idx = 0;
    for (final raw in rawTracks) {
      if (raw is Map<String, dynamic>) {
        tracks.add(AlbumTrackItem.fromMap(raw, index: idx));
        idx++;
      }
    }

    final computedDuration = tracks.fold<int>(
      0,
      (sum, item) => sum + item.track.durationSeconds,
    );

    return AlbumDetailsPayload(
      album: album,
      artist: artist,
      tracks: tracks,
      trackCount: (data['trackCount'] as num?)?.toInt() ?? tracks.length,
      totalDurationSeconds:
          (data['totalDurationSeconds'] as num?)?.toInt() ?? computedDuration,
      aiSynthesizedCount: (data['aiSynthesizedCount'] as num?)?.toInt() ?? 0,
      isSaved: data['isSaved'] as bool? ?? false,
    );
  }
}
