import '../../home/models/home_feed_model.dart';

/// Canonical album record loaded from MongoDB `albums` (SRS FR-ALB-01).
class AlbumRecord {
  const AlbumRecord({
    required this.albumId,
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

  final String albumId;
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

  /// Canonical release type (`album`, `ep`, `single`, `compilation`, `remix`),
  /// inferred honestly from `trackIds.length` when not explicitly stored.
  String get effectiveReleaseType {
    final raw = releaseType?.trim().toLowerCase();
    if (raw != null && raw.isNotEmpty) return raw;
    if (trackIds.length >= 7) return 'album';
    if (trackIds.length >= 2) return 'ep';
    return 'single';
  }

  factory AlbumRecord.fromDocument(Map<String, dynamic> doc) {
    final rawGenres = doc['genres'];
    final rawTrackIds = doc['trackIds'];
    final rawReleaseDate = doc['releaseDate'];
    final releaseDateStr = rawReleaseDate is DateTime
        ? rawReleaseDate.toUtc().toIso8601String()
        : (rawReleaseDate is String && rawReleaseDate.trim().isNotEmpty
              ? rawReleaseDate.trim()
              : null);
    return AlbumRecord(
      albumId: (doc['albumId'] as String?) ?? '',
      title: (doc['title'] as String?) ?? '',
      artistId: (doc['artistId'] as String?) ?? '',
      artistName: (doc['artistName'] as String?) ?? '',
      coverUrl:
          (doc['coverUrl'] as String?) ??
          (doc['artworkUrl'] as String?) ??
          (doc['artworkRef'] as String?),
      releaseYear: (doc['releaseYear'] as num?)?.toInt(),
      releaseDate: releaseDateStr,
      description:
          (doc['description'] as String?) ?? (doc['linerNotes'] as String?),
      producer: (doc['producer'] as String?) ?? (doc['label'] as String?),
      releaseType: doc['releaseType'] as String?,
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      trackIds: rawTrackIds is List
          ? rawTrackIds.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }

  Map<String, Object?> toApiJson() => <String, Object?>{
    'id': albumId,
    'title': title,
    'artistId': artistId,
    'artistName': artistName,
    'coverUrl': coverUrl,
    'artworkUrl': coverUrl,
    'releaseYear': releaseYear,
    if (releaseDate != null) 'releaseDate': releaseDate,
    if (description != null && description!.trim().isNotEmpty)
      'description': description,
    if (producer != null && producer!.trim().isNotEmpty) 'producer': producer,
    'releaseType': effectiveReleaseType,
    'genres': genres,
    'trackIds': trackIds,
  };
}

/// Artist metadata joined from MongoDB `artists` for Album Details.
class AlbumArtistSummary {
  const AlbumArtistSummary({
    required this.artistId,
    required this.name,
    this.bio,
    this.imageUrl,
    this.genres = const <String>[],
  });

  final String artistId;
  final String name;
  final String? bio;
  final String? imageUrl;
  final List<String> genres;

  factory AlbumArtistSummary.fromDocument(Map<String, dynamic> doc) {
    final rawGenres = doc['genres'];
    return AlbumArtistSummary(
      artistId: (doc['artistId'] as String?) ?? '',
      name: (doc['name'] as String?) ?? '',
      bio: (doc['bio'] as String?) ?? (doc['biography'] as String?),
      imageUrl: (doc['imageUrl'] as String?) ?? (doc['imageRef'] as String?),
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }

  Map<String, Object?> toApiJson() => <String, Object?>{
    'id': artistId,
    'name': name,
    if (bio != null && bio!.trim().isNotEmpty) 'bio': bio,
    'imageUrl': imageUrl,
    'genres': genres,
  };
}

/// Ordered album track entry enriched with user-specific `isLiked` state.
class AlbumTrackEntry {
  const AlbumTrackEntry({
    required this.trackNumber,
    required this.track,
    this.isLiked = false,
  });

  final int trackNumber;
  final CatalogTrackRecord track;
  final bool isLiked;

  Map<String, Object?> toApiJson() => <String, Object?>{
    ...track.toApiJson(isLiked: isLiked),
    'trackNumber': trackNumber,
  };
}
