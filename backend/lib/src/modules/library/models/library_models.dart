import '../../home/models/home_feed_model.dart';

/// User-owned playlist document stored in MongoDB `playlists`.
class LibraryPlaylistRecord {
  const LibraryPlaylistRecord({
    required this.playlistId,
    required this.ownerId,
    required this.name,
    this.description,
    this.artworkUrl,
    this.visibility = 'private',
    this.trackIds = const <String>[],
    this.totalDurationSeconds = 0,
    this.isAiGenerated = false,
    this.createdAt,
    this.updatedAt,
  });

  final String playlistId;
  final String ownerId;
  final String name;
  final String? description;
  final String? artworkUrl;
  final String visibility;
  final List<String> trackIds;
  final int totalDurationSeconds;
  final bool isAiGenerated;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  DateTime? get effectiveDate => updatedAt ?? createdAt;

  factory LibraryPlaylistRecord.fromDocument(Map<String, dynamic> doc) {
    final rawIds = doc['trackIds'];
    return LibraryPlaylistRecord(
      playlistId: (doc['playlistId'] as String?) ?? '',
      ownerId: (doc['ownerId'] as String?) ?? '',
      name: (doc['name'] as String?) ?? '',
      description: doc['description'] as String?,
      artworkUrl:
          (doc['artworkUrl'] as String?) ??
          (doc['coverUrl'] as String?) ??
          (doc['artworkRef'] as String?),
      visibility: (doc['visibility'] as String?) ?? 'private',
      trackIds: rawIds is List
          ? rawIds.whereType<String>().toList(growable: false)
          : const <String>[],
      totalDurationSeconds: (doc['totalDurationSeconds'] as num?)?.toInt() ?? 0,
      isAiGenerated: (doc['isAiGenerated'] as bool?) ?? false,
      createdAt: _parseDate(doc['createdAt']),
      updatedAt: _parseDate(doc['updatedAt']),
    );
  }

  Map<String, Object?> toApiJson() => <String, Object?>{
    'id': playlistId,
    'ownerId': ownerId,
    'title': name,
    'description': description,
    'artworkUrl': artworkUrl,
    'visibility': visibility,
    'trackIds': trackIds,
    'trackCount': trackIds.length,
    'totalDurationSeconds': totalDurationSeconds,
    'isAiGenerated': isAiGenerated,
    'category': 'playlist',
    if (effectiveDate != null)
      'savedAt': effectiveDate!.toUtc().toIso8601String(),
  };
}

/// User-liked track enriched with catalog metadata and `liked_tracks.createdAt`.
class LibraryLikedTrackRecord {
  const LibraryLikedTrackRecord({required this.track, this.likedAt});

  final CatalogTrackRecord track;
  final DateTime? likedAt;

  Map<String, Object?> toApiJson() => <String, Object?>{
    ...track.toApiJson(isLiked: true),
    'category': track.isAiSynthesized ? 'ai_synthesis' : 'song',
    if (likedAt != null) 'savedAt': likedAt!.toUtc().toIso8601String(),
  };
}

/// User listening history item enriched with catalog metadata.
class LibraryRecentTrackRecord {
  const LibraryRecentTrackRecord({
    required this.track,
    required this.playedAt,
    this.listenedSeconds = 0,
    this.isLiked = false,
  });

  final CatalogTrackRecord track;
  final DateTime playedAt;
  final int listenedSeconds;
  final bool isLiked;

  Map<String, Object?> toApiJson() => <String, Object?>{
    ...track.toApiJson(isLiked: isLiked),
    'category': 'recent',
    'listenedSeconds': listenedSeconds,
    'savedAt': playedAt.toUtc().toIso8601String(),
  };
}

/// Saved album record joined from `saved_albums` + `albums`.
class LibrarySavedAlbumRecord {
  const LibrarySavedAlbumRecord({
    required this.albumId,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.artworkUrl,
    this.releaseYear,
    this.genres = const <String>[],
    this.trackIds = const <String>[],
    this.savedAt,
  });

  final String albumId;
  final String title;
  final String artistId;
  final String artistName;
  final String? artworkUrl;
  final int? releaseYear;
  final List<String> genres;
  final List<String> trackIds;
  final DateTime? savedAt;

  factory LibrarySavedAlbumRecord.fromDocument(
    Map<String, dynamic> doc, {
    DateTime? savedAt,
  }) {
    final rawGenres = doc['genres'];
    final rawTrackIds = doc['trackIds'];
    return LibrarySavedAlbumRecord(
      albumId: (doc['albumId'] as String?) ?? '',
      title: (doc['title'] as String?) ?? '',
      artistId: (doc['artistId'] as String?) ?? '',
      artistName: (doc['artistName'] as String?) ?? '',
      artworkUrl:
          (doc['artworkUrl'] as String?) ??
          (doc['coverUrl'] as String?) ??
          (doc['artworkRef'] as String?),
      releaseYear: (doc['releaseYear'] as num?)?.toInt(),
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      trackIds: rawTrackIds is List
          ? rawTrackIds.whereType<String>().toList(growable: false)
          : const <String>[],
      savedAt: savedAt,
    );
  }

  Map<String, Object?> toApiJson() => <String, Object?>{
    'id': albumId,
    'title': title,
    'artistId': artistId,
    'artistName': artistName,
    'subtitle': artistName,
    'artworkUrl': artworkUrl,
    'coverUrl': artworkUrl,
    'releaseYear': releaseYear,
    'genres': genres,
    'trackIds': trackIds,
    'trackCount': trackIds.length,
    'category': 'album',
    if (savedAt != null) 'savedAt': savedAt!.toUtc().toIso8601String(),
  };
}

/// Followed artist record joined from `followed_artists` + `artists`.
class LibraryFollowedArtistRecord {
  const LibraryFollowedArtistRecord({
    required this.artistId,
    required this.name,
    this.bio,
    this.imageUrl,
    this.genres = const <String>[],
    this.followedAt,
  });

  final String artistId;
  final String name;
  final String? bio;
  final String? imageUrl;
  final List<String> genres;
  final DateTime? followedAt;

  factory LibraryFollowedArtistRecord.fromDocument(
    Map<String, dynamic> doc, {
    DateTime? followedAt,
  }) {
    final rawGenres = doc['genres'];
    return LibraryFollowedArtistRecord(
      artistId: (doc['artistId'] as String?) ?? '',
      name: (doc['name'] as String?) ?? '',
      bio: (doc['bio'] as String?) ?? (doc['biography'] as String?),
      imageUrl: (doc['imageUrl'] as String?) ?? (doc['imageRef'] as String?),
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      followedAt: followedAt,
    );
  }

  Map<String, Object?> toApiJson() => <String, Object?>{
    'id': artistId,
    'title': name,
    'name': name,
    'subtitle': genres.isNotEmpty ? genres.first : 'Artist',
    'bio': bio,
    'artworkUrl': imageUrl,
    'imageUrl': imageUrl,
    'genres': genres,
    'category': 'artist',
    if (followedAt != null) 'savedAt': followedAt!.toUtc().toIso8601String(),
  };
}

DateTime? _parseDate(Object? raw) {
  if (raw is DateTime) return raw.toUtc();
  if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw)?.toUtc();
  return null;
}
