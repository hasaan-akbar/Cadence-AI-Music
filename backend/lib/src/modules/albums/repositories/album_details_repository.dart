import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../home/models/home_feed_model.dart';
import '../models/album_details_model.dart';

/// Read-only repository contract for resolving canonical Album Details from
/// MongoDB `albums`, `artists`, `tracks`, `saved_albums`, and `liked_tracks`
/// (SRS FR-ALB-01, FR-LIB-01, BR-002).
abstract interface class AlbumDetailsRepository {
  Future<AlbumRecord?> findAlbumById(String albumId);

  Future<AlbumArtistSummary?> findArtistById(String artistId);

  Future<List<CatalogTrackRecord>> findTracksForAlbum({
    required String albumId,
    required List<String> trackIds,
  });

  Future<bool> isAlbumSavedByUser({
    required String userId,
    required String albumId,
  });

  Future<Set<String>> findLikedTrackIds({
    required String userId,
    required List<String> trackIds,
  });
}

/// MongoDB implementation reusing existing catalog and user-library collections.
class MongoAlbumDetailsRepository implements AlbumDetailsRepository {
  const MongoAlbumDetailsRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<AlbumRecord?> findAlbumById(String albumId) async {
    final albums = await _connection.getCollection(DatabaseCollections.albums);
    final doc = await albums.findOne(where.eq('albumId', albumId));
    if (doc == null) return null;
    return AlbumRecord.fromDocument(doc);
  }

  @override
  Future<AlbumArtistSummary?> findArtistById(String artistId) async {
    if (artistId.isEmpty) return null;
    final artists = await _connection.getCollection(DatabaseCollections.artists);
    final doc = await artists.findOne(where.eq('artistId', artistId));
    if (doc == null) return null;
    return AlbumArtistSummary.fromDocument(doc);
  }

  @override
  Future<List<CatalogTrackRecord>> findTracksForAlbum({
    required String albumId,
    required List<String> trackIds,
  }) async {
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final byId = <String, CatalogTrackRecord>{};

    if (trackIds.isNotEmpty) {
      final byIdDocs = await tracks
          .find(where.oneFrom('trackId', trackIds))
          .toList();
      for (final doc in byIdDocs) {
        final id = doc['trackId'];
        if (id is String && id.isNotEmpty) {
          byId[id] = CatalogTrackRecord.fromDocument(doc);
        }
      }
    }

    // Also include any catalog tracks linked via `tracks.albumId == albumId`.
    final byAlbumDocs = await tracks
        .find(where.eq('albumId', albumId))
        .toList();
    final extraTracks = <CatalogTrackRecord>[];
    for (final doc in byAlbumDocs) {
      final id = doc['trackId'];
      if (id is String && id.isNotEmpty && !byId.containsKey(id)) {
        final record = CatalogTrackRecord.fromDocument(doc);
        byId[id] = record;
        extraTracks.add(record);
      }
    }

    final ordered = <CatalogTrackRecord>[
      for (final id in trackIds)
        if (byId.containsKey(id)) byId[id]!,
      ...extraTracks,
    ];
    return ordered;
  }

  @override
  Future<bool> isAlbumSavedByUser({
    required String userId,
    required String albumId,
  }) async {
    final saved = await _connection.getCollection(DatabaseCollections.savedAlbums);
    final doc = await saved.findOne(
      where.eq('userId', userId).eq('albumId', albumId),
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
}
