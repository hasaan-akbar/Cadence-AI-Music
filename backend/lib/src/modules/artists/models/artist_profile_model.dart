import '../../albums/models/album_details_model.dart';
import '../../home/models/home_feed_model.dart';

/// Canonical artist profile document stored in MongoDB `artists` (SRS FR-ART-01).
class ArtistRecord {
  const ArtistRecord({
    required this.artistId,
    required this.name,
    this.bio,
    this.imageUrl,
    this.bannerUrl,
    this.monthlyListeners = 0,
    this.verified = false,
    this.genres = const <String>[],
  });

  final String artistId;
  final String name;
  final String? bio;
  final String? imageUrl;
  final String? bannerUrl;
  final int monthlyListeners;
  final bool verified;
  final List<String> genres;

  factory ArtistRecord.fromDocument(Map<String, dynamic> doc) {
    final rawGenres = doc['genres'];
    return ArtistRecord(
      artistId: (doc['artistId'] as String?) ?? '',
      name: (doc['name'] as String?) ?? '',
      bio: (doc['bio'] as String?) ?? (doc['biography'] as String?),
      imageUrl: (doc['imageUrl'] as String?) ?? (doc['imageRef'] as String?),
      bannerUrl: (doc['bannerUrl'] as String?) ?? (doc['coverUrl'] as String?),
      monthlyListeners: (doc['monthlyListeners'] as num?)?.toInt() ?? 0,
      verified: (doc['verified'] as bool?) ?? false,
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
    if (bannerUrl != null && bannerUrl!.trim().isNotEmpty)
      'bannerUrl': bannerUrl,
    'monthlyListeners': monthlyListeners,
    'verified': verified,
    'genres': genres,
  };
}

/// Ranked popular track entry for an artist profile.
class ArtistPopularTrackEntry {
  const ArtistPopularTrackEntry({
    required this.rank,
    required this.track,
    this.isLiked = false,
  });

  final int rank;
  final CatalogTrackRecord track;
  final bool isLiked;

  Map<String, Object?> toApiJson() => <String, Object?>{
    ...track.toApiJson(isLiked: isLiked, rank: rank),
  };
}

/// Public or user-owned playlist featuring tracks from the artist.
class ArtistAppearsOnPlaylist {
  const ArtistAppearsOnPlaylist({
    required this.playlistId,
    required this.name,
    this.description,
    this.artworkUrl,
    this.trackCount = 0,
  });

  final String playlistId;
  final String name;
  final String? description;
  final String? artworkUrl;
  final int trackCount;

  factory ArtistAppearsOnPlaylist.fromDocument(Map<String, dynamic> doc) {
    final rawIds = doc['trackIds'];
    return ArtistAppearsOnPlaylist(
      playlistId: (doc['playlistId'] as String?) ?? '',
      name: (doc['name'] as String?) ?? '',
      description: doc['description'] as String?,
      artworkUrl:
          (doc['artworkUrl'] as String?) ?? (doc['artworkRef'] as String?),
      trackCount: rawIds is List ? rawIds.length : 0,
    );
  }

  Map<String, Object?> toApiJson() => <String, Object?>{
    'id': playlistId,
    'title': name,
    if (description != null && description!.trim().isNotEmpty)
      'description': description,
    'artworkUrl': artworkUrl,
    'trackCount': trackCount,
  };
}

/// Helper converting an [AlbumRecord] to the Artist Profile discography shape.
Map<String, Object?> artistAlbumToApiJson(AlbumRecord album) =>
    <String, Object?>{
      ...album.toApiJson(),
      'trackCount': album.trackIds.length,
    };
