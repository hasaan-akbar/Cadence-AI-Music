import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../home/models/home_feed_model.dart';
import '../models/playlist_record_model.dart';

/// Repository contract for playlist queries, track resolution, and owner-scoped
/// mutations backed by MongoDB `playlists`, `tracks`, and `liked_tracks`
/// (SRS FR-PL-01..04, BR-001, BR-002).
abstract interface class PlaylistsRepository {
  /// Returns playlists accessible to [userId]:
  /// - When [userId] is null/empty (guest): ONLY `visibility == 'public'` playlists.
  /// - When [userId] is present: playlists where `ownerId == userId` OR `visibility == 'public'`.
  Future<List<PlaylistRecord>> fetchAccessiblePlaylists({String? userId});

  Future<PlaylistRecord?> findPlaylistById(String playlistId);

  Future<PlaylistRecord> createPlaylist(PlaylistRecord record);

  Future<PlaylistRecord> updatePlaylist(PlaylistRecord record);

  Future<bool> deletePlaylist({
    required String playlistId,
    required String ownerId,
  });

  /// Resolves canonical catalogue tracks matching [trackIds], preserving the
  /// exact order of [trackIds] and skipping missing IDs.
  Future<List<CatalogTrackRecord>> findTracksByIds(List<String> trackIds);

  Future<CatalogTrackRecord?> findTrackById(String trackId);

  /// Returns the subset of [trackIds] currently liked by [userId].
  Future<Set<String>> findLikedTrackIds({
    required String userId,
    required List<String> trackIds,
  });
}

/// MongoDB implementation enforcing strict owner/visibility isolation.
class MongoPlaylistsRepository implements PlaylistsRepository {
  const MongoPlaylistsRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<PlaylistRecord>> fetchAccessiblePlaylists({
    String? userId,
  }) async {
    final playlists = await _connection.getCollection(DatabaseCollections.playlists);
    final byId = <String, PlaylistRecord>{};

    if (userId != null && userId.isNotEmpty) {
      final ownedDocs = await playlists
          .find(
            where.eq('ownerId', userId).sortBy('updatedAt', descending: true),
          )
          .toList();
      for (final doc in ownedDocs) {
        final record = PlaylistRecord.fromDocument(doc);
        if (record.playlistId.isNotEmpty) {
          byId[record.playlistId] = record;
        }
      }
    }

    final publicDocs = await playlists
        .find(
          where
              .eq('visibility', 'public')
              .sortBy('updatedAt', descending: true),
        )
        .toList();
    for (final doc in publicDocs) {
      final record = PlaylistRecord.fromDocument(doc);
      if (record.playlistId.isNotEmpty &&
          !byId.containsKey(record.playlistId)) {
        byId[record.playlistId] = record;
      }
    }

    return byId.values.toList(growable: false);
  }

  @override
  Future<PlaylistRecord?> findPlaylistById(String playlistId) async {
    final playlists = await _connection.getCollection(DatabaseCollections.playlists);
    final doc = await playlists.findOne(where.eq('playlistId', playlistId));
    if (doc == null) return null;
    return PlaylistRecord.fromDocument(doc);
  }

  @override
  Future<PlaylistRecord> createPlaylist(PlaylistRecord record) async {
    final playlists = await _connection.getCollection(DatabaseCollections.playlists);
    await playlists.insertOne(record.toDocument());
    return record;
  }

  @override
  Future<PlaylistRecord> updatePlaylist(PlaylistRecord record) async {
    final playlists = await _connection.getCollection(DatabaseCollections.playlists);
    var modifier = modify
        .set('name', record.name)
        .set('description', record.description)
        .set('artworkUrl', record.artworkUrl)
        .set('artworkRef', record.artworkUrl)
        .set('visibility', record.visibility)
        .set('trackIds', record.trackIds)
        .set('totalDurationSeconds', record.totalDurationSeconds)
        .set('updatedAt', (record.updatedAt ?? DateTime.now().toUtc()).toUtc());
    if (record.artworkMediaId != null) {
      modifier = modifier.set('artworkMediaId', record.artworkMediaId);
    } else {
      modifier = modifier.unset('artworkMediaId');
    }

    await playlists.updateOne(
      where.eq('playlistId', record.playlistId).eq('ownerId', record.ownerId),
      modifier,
    );
    return record;
  }

  @override
  Future<bool> deletePlaylist({
    required String playlistId,
    required String ownerId,
  }) async {
    final playlists = await _connection.getCollection(DatabaseCollections.playlists);
    final result = await playlists.deleteOne(
      where.eq('playlistId', playlistId).eq('ownerId', ownerId),
    );
    return result.nRemoved > 0;
  }

  @override
  Future<List<CatalogTrackRecord>> findTracksByIds(
    List<String> trackIds,
  ) async {
    if (trackIds.isEmpty) return const <CatalogTrackRecord>[];
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final docs = await tracks.find(where.oneFrom('trackId', trackIds)).toList();
    final byId = <String, CatalogTrackRecord>{
      for (final doc in docs)
        if (doc['trackId'] is String)
          doc['trackId'] as String: CatalogTrackRecord.fromDocument(doc),
    };
    return <CatalogTrackRecord>[
      for (final id in trackIds)
        if (byId.containsKey(id)) byId[id]!,
    ];
  }

  @override
  Future<CatalogTrackRecord?> findTrackById(String trackId) async {
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final doc = await tracks.findOne(where.eq('trackId', trackId));
    if (doc == null) return null;
    return CatalogTrackRecord.fromDocument(doc);
  }

  @override
  Future<Set<String>> findLikedTrackIds({
    required String userId,
    required List<String> trackIds,
  }) async {
    if (userId.isEmpty || trackIds.isEmpty) return const <String>{};
    final liked = await _connection.getCollection(DatabaseCollections.likedTracks);
    final docs = await liked
        .find(where.eq('userId', userId).oneFrom('trackId', trackIds))
        .toList();
    return docs.map((d) => d['trackId']).whereType<String>().toSet();
  }
}
