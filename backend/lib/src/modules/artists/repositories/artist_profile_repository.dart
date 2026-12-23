import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../albums/models/album_details_model.dart';
import '../../home/models/home_feed_model.dart';
import '../models/artist_profile_model.dart';

/// Read-only repository contract for resolving Artist Profile data from
/// canonical MongoDB collections (`artists`, `tracks`, `albums`, `playlists`,
/// `followed_artists`, `liked_tracks`, SRS FR-ART-01, FR-LIB-04, BR-002).
abstract interface class ArtistProfileRepository {
  Future<ArtistRecord?> findArtistById(String artistId);

  Future<List<CatalogTrackRecord>> findPopularTracksByArtist(
    String artistId, {
    int limit = 10,
  });

  Future<List<AlbumRecord>> findAlbumsByArtist(String artistId);

  Future<List<ArtistAppearsOnPlaylist>> findAppearsOnPlaylists({
    required List<String> trackIds,
    String? userId,
    int limit = 6,
  });

  Future<List<ArtistRecord>> findRelatedArtists({
    required String artistId,
    required List<String> genres,
    int limit = 8,
  });

  Future<bool> isFollowingArtist({
    required String userId,
    required String artistId,
  });

  Future<Set<String>> findLikedTrackIds({
    required String userId,
    required List<String> trackIds,
  });

  Future<Set<String>> findSavedAlbumIds({
    required String userId,
    required List<String> albumIds,
  });
}

/// MongoDB implementation strictly enforcing playlist visibility and per-user
/// follow/like isolation.
class MongoArtistProfileRepository implements ArtistProfileRepository {
  const MongoArtistProfileRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<ArtistRecord?> findArtistById(String artistId) async {
    final artists = await _connection.getCollection(DatabaseCollections.artists);
    final doc = await artists.findOne(where.eq('artistId', artistId));
    if (doc == null) return null;
    return ArtistRecord.fromDocument(doc);
  }

  @override
  Future<List<CatalogTrackRecord>> findPopularTracksByArtist(
    String artistId, {
    int limit = 10,
  }) async {
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final docs = await tracks
        .find(
          where
              .eq('artistId', artistId)
              .sortBy('playCount', descending: true)
              .sortBy('trendingScore', descending: true)
              .limit(limit),
        )
        .toList();
    return docs.map(CatalogTrackRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<List<AlbumRecord>> findAlbumsByArtist(String artistId) async {
    final albums = await _connection.getCollection(DatabaseCollections.albums);
    final docs = await albums
        .find(
          where
              .eq('artistId', artistId)
              .sortBy('releaseYear', descending: true)
              .sortBy('title'),
        )
        .toList();
    return docs.map(AlbumRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<List<ArtistAppearsOnPlaylist>> findAppearsOnPlaylists({
    required List<String> trackIds,
    String? userId,
    int limit = 6,
  }) async {
    if (trackIds.isEmpty) return const <ArtistAppearsOnPlaylist>[];
    final playlists = await _connection.getCollection(DatabaseCollections.playlists);
    final docs = await playlists
        .find(where.oneFrom('trackIds', trackIds).limit(limit * 3))
        .toList();

    final visible = <ArtistAppearsOnPlaylist>[];
    for (final doc in docs) {
      final visibility = (doc['visibility'] as String?) ?? 'private';
      final ownerId = doc['ownerId'] as String?;
      final isPublic = visibility == 'public';
      final isOwned = userId != null && userId.isNotEmpty && ownerId == userId;
      if (isPublic || isOwned) {
        visible.add(ArtistAppearsOnPlaylist.fromDocument(doc));
        if (visible.length >= limit) break;
      }
    }
    return visible;
  }

  @override
  Future<List<ArtistRecord>> findRelatedArtists({
    required String artistId,
    required List<String> genres,
    int limit = 8,
  }) async {
    final artists = await _connection.getCollection(DatabaseCollections.artists);
    final selector = genres.isNotEmpty
        ? where.ne('artistId', artistId).oneFrom('genres', genres).limit(limit)
        : where.ne('artistId', artistId).limit(limit);
    final docs = await artists.find(selector).toList();
    return docs.map(ArtistRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<bool> isFollowingArtist({
    required String userId,
    required String artistId,
  }) async {
    final followed = await _connection.getCollection(
      DatabaseCollections.followedArtists,
    );
    final doc = await followed.findOne(
      where.eq('userId', userId).eq('artistId', artistId),
    );
    return doc != null;
  }

  @override
  Future<Set<String>> findLikedTrackIds({
    required String userId,
    required List<String> trackIds,
  }) async {
    if (trackIds.isEmpty) return const <String>{};
    final liked = await _connection.getCollection(DatabaseCollections.likedTracks);
    final docs = await liked
        .find(where.eq('userId', userId).oneFrom('trackId', trackIds))
        .toList();
    return docs.map((d) => d['trackId']).whereType<String>().toSet();
  }

  @override
  Future<Set<String>> findSavedAlbumIds({
    required String userId,
    required List<String> albumIds,
  }) async {
    if (albumIds.isEmpty) return const <String>{};
    final saved = await _connection.getCollection(DatabaseCollections.savedAlbums);
    final docs = await saved
        .find(where.eq('userId', userId).oneFrom('albumId', albumIds))
        .toList();
    return docs.map((d) => d['albumId']).whereType<String>().toSet();
  }
}
