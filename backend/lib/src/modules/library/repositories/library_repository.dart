import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../home/models/home_feed_model.dart';
import '../models/library_models.dart';

/// Repository contract for strictly user-scoped personal library data
/// (`playlists`, `liked_tracks`, `saved_albums`, `followed_artists`,
/// and `listening_history`, SRS FR-LIB-01..04, BR-001, BR-002).
abstract interface class LibraryRepository {
  Future<List<LibraryPlaylistRecord>> fetchOwnedPlaylists(String userId);

  Future<List<LibraryLikedTrackRecord>> fetchLikedTracks(String userId);

  Future<List<LibrarySavedAlbumRecord>> fetchSavedAlbums(String userId);

  Future<List<LibraryFollowedArtistRecord>> fetchFollowedArtists(String userId);

  Future<List<LibraryRecentTrackRecord>> fetchRecentActivity(
    String userId, {
    int limit = 20,
  });

  Future<bool> trackExists(String trackId);

  Future<bool> addLikedTrack({required String userId, required String trackId});

  Future<bool> removeLikedTrack({
    required String userId,
    required String trackId,
  });

  Future<bool> albumExists(String albumId);

  Future<bool> saveAlbum({required String userId, required String albumId});

  Future<bool> removeSavedAlbum({
    required String userId,
    required String albumId,
  });

  Future<bool> toggleSavedAlbum({
    required String userId,
    required String albumId,
  });

  Future<bool> artistExists(String artistId);

  Future<bool> toggleFollowedArtist({
    required String userId,
    required String artistId,
  });
}

/// MongoDB implementation enforcing strict `userId` / `ownerId` isolation on
/// every query and mutation.
class MongoLibraryRepository implements LibraryRepository {
  const MongoLibraryRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<LibraryPlaylistRecord>> fetchOwnedPlaylists(String userId) async {
    final playlists = await _connection.getCollection(DatabaseCollections.playlists);
    final docs = await playlists
        .find(where.eq('ownerId', userId).sortBy('updatedAt', descending: true))
        .toList();
    return docs.map(LibraryPlaylistRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<List<LibraryLikedTrackRecord>> fetchLikedTracks(String userId) async {
    final liked = await _connection.getCollection(DatabaseCollections.likedTracks);
    final likeDocs = await liked
        .find(where.eq('userId', userId).sortBy('createdAt', descending: true))
        .toList();
    if (likeDocs.isEmpty) return const <LibraryLikedTrackRecord>[];

    final orderedIds = <String>[];
    final likedAtById = <String, DateTime?>{};
    for (final doc in likeDocs) {
      final trackId = doc['trackId'];
      if (trackId is String &&
          trackId.isNotEmpty &&
          !likedAtById.containsKey(trackId)) {
        orderedIds.add(trackId);
        final rawDate = doc['createdAt'];
        likedAtById[trackId] = rawDate is DateTime
            ? rawDate.toUtc()
            : (rawDate is String ? DateTime.tryParse(rawDate)?.toUtc() : null);
      }
    }
    if (orderedIds.isEmpty) return const <LibraryLikedTrackRecord>[];

    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final trackDocs = await tracks
        .find(where.oneFrom('trackId', orderedIds))
        .toList();
    final byId = <String, CatalogTrackRecord>{
      for (final doc in trackDocs)
        if (doc['trackId'] is String)
          doc['trackId'] as String: CatalogTrackRecord.fromDocument(doc),
    };

    return <LibraryLikedTrackRecord>[
      for (final id in orderedIds)
        if (byId.containsKey(id))
          LibraryLikedTrackRecord(track: byId[id]!, likedAt: likedAtById[id]),
    ];
  }

  @override
  Future<List<LibrarySavedAlbumRecord>> fetchSavedAlbums(String userId) async {
    final saved = await _connection.getCollection(DatabaseCollections.savedAlbums);
    final savedDocs = await saved
        .find(where.eq('userId', userId).sortBy('createdAt', descending: true))
        .toList();
    if (savedDocs.isEmpty) return const <LibrarySavedAlbumRecord>[];

    final orderedIds = <String>[];
    final savedAtById = <String, DateTime?>{};
    for (final doc in savedDocs) {
      final albumId = doc['albumId'];
      if (albumId is String &&
          albumId.isNotEmpty &&
          !savedAtById.containsKey(albumId)) {
        orderedIds.add(albumId);
        final rawDate = doc['createdAt'];
        savedAtById[albumId] = rawDate is DateTime
            ? rawDate.toUtc()
            : (rawDate is String ? DateTime.tryParse(rawDate)?.toUtc() : null);
      }
    }
    if (orderedIds.isEmpty) return const <LibrarySavedAlbumRecord>[];

    final albums = await _connection.getCollection(DatabaseCollections.albums);
    final albumDocs = await albums
        .find(where.oneFrom('albumId', orderedIds))
        .toList();
    final byId = <String, Map<String, dynamic>>{
      for (final doc in albumDocs)
        if (doc['albumId'] is String) doc['albumId'] as String: doc,
    };

    return <LibrarySavedAlbumRecord>[
      for (final id in orderedIds)
        if (byId.containsKey(id))
          LibrarySavedAlbumRecord.fromDocument(
            byId[id]!,
            savedAt: savedAtById[id],
          ),
    ];
  }

  @override
  Future<List<LibraryFollowedArtistRecord>> fetchFollowedArtists(
    String userId,
  ) async {
    final followed = await _connection.getCollection(
      DatabaseCollections.followedArtists,
    );
    final followDocs = await followed
        .find(where.eq('userId', userId).sortBy('createdAt', descending: true))
        .toList();
    if (followDocs.isEmpty) return const <LibraryFollowedArtistRecord>[];

    final orderedIds = <String>[];
    final followedAtById = <String, DateTime?>{};
    for (final doc in followDocs) {
      final artistId = doc['artistId'];
      if (artistId is String &&
          artistId.isNotEmpty &&
          !followedAtById.containsKey(artistId)) {
        orderedIds.add(artistId);
        final rawDate = doc['createdAt'];
        followedAtById[artistId] = rawDate is DateTime
            ? rawDate.toUtc()
            : (rawDate is String ? DateTime.tryParse(rawDate)?.toUtc() : null);
      }
    }
    if (orderedIds.isEmpty) return const <LibraryFollowedArtistRecord>[];

    final artists = await _connection.getCollection(DatabaseCollections.artists);
    final artistDocs = await artists
        .find(where.oneFrom('artistId', orderedIds))
        .toList();
    final byId = <String, Map<String, dynamic>>{
      for (final doc in artistDocs)
        if (doc['artistId'] is String) doc['artistId'] as String: doc,
    };

    return <LibraryFollowedArtistRecord>[
      for (final id in orderedIds)
        if (byId.containsKey(id))
          LibraryFollowedArtistRecord.fromDocument(
            byId[id]!,
            followedAt: followedAtById[id],
          ),
    ];
  }

  @override
  Future<List<LibraryRecentTrackRecord>> fetchRecentActivity(
    String userId, {
    int limit = 20,
  }) async {
    final history = await _connection.getCollection(
      DatabaseCollections.listeningHistory,
    );
    final events = await history
        .find(
          where
              .eq('userId', userId)
              .sortBy('playedAt', descending: true)
              .limit(limit * 3),
        )
        .toList();
    if (events.isEmpty) return const <LibraryRecentTrackRecord>[];

    final ordered = <({String trackId, DateTime playedAt, int listened})>[];
    final seen = <String>{};
    for (final event in events) {
      final trackId = event['trackId'];
      if (trackId is String && trackId.isNotEmpty && seen.add(trackId)) {
        final rawPlayed = event['playedAt'];
        final playedAt = rawPlayed is DateTime
            ? rawPlayed.toUtc()
            : (rawPlayed is String
                  ? (DateTime.tryParse(rawPlayed)?.toUtc() ??
                        DateTime.now().toUtc())
                  : DateTime.now().toUtc());
        ordered.add((
          trackId: trackId,
          playedAt: playedAt,
          listened: (event['listenedSeconds'] as num?)?.toInt() ?? 0,
        ));
        if (ordered.length >= limit) break;
      }
    }
    if (ordered.isEmpty) return const <LibraryRecentTrackRecord>[];

    final ids = ordered.map((e) => e.trackId).toList(growable: false);
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final docs = await tracks.find(where.oneFrom('trackId', ids)).toList();
    final byId = <String, CatalogTrackRecord>{
      for (final doc in docs)
        if (doc['trackId'] is String)
          doc['trackId'] as String: CatalogTrackRecord.fromDocument(doc),
    };

    final liked = await _connection.getCollection(DatabaseCollections.likedTracks);
    final likedDocs = await liked
        .find(where.eq('userId', userId).oneFrom('trackId', ids))
        .toList();
    final likedSet = likedDocs
        .map((d) => d['trackId'])
        .whereType<String>()
        .toSet();

    return <LibraryRecentTrackRecord>[
      for (final entry in ordered)
        if (byId.containsKey(entry.trackId))
          LibraryRecentTrackRecord(
            track: byId[entry.trackId]!,
            playedAt: entry.playedAt,
            listenedSeconds: entry.listened,
            isLiked: likedSet.contains(entry.trackId),
          ),
    ];
  }

  @override
  Future<bool> trackExists(String trackId) async {
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final doc = await tracks.findOne(where.eq('trackId', trackId));
    return doc != null;
  }

  @override
  Future<bool> addLikedTrack({
    required String userId,
    required String trackId,
  }) async {
    final liked = await _connection.getCollection(DatabaseCollections.likedTracks);
    final existing = await liked.findOne(
      where.eq('userId', userId).eq('trackId', trackId),
    );
    if (existing != null) {
      return false;
    }
    try {
      await liked.insertOne(<String, Object?>{
        'userId': userId,
        'trackId': trackId,
        'createdAt': DateTime.now().toUtc(),
      });
      return true;
    } catch (_) {
      // Guard against concurrent duplicate inserts on the unique compound index.
      final concurrent = await liked.findOne(
        where.eq('userId', userId).eq('trackId', trackId),
      );
      if (concurrent != null) return false;
      rethrow;
    }
  }

  @override
  Future<bool> removeLikedTrack({
    required String userId,
    required String trackId,
  }) async {
    final liked = await _connection.getCollection(DatabaseCollections.likedTracks);
    final result = await liked.deleteOne(
      where.eq('userId', userId).eq('trackId', trackId),
    );
    return result.nRemoved > 0;
  }

  @override
  Future<bool> albumExists(String albumId) async {
    final albums = await _connection.getCollection(DatabaseCollections.albums);
    final doc = await albums.findOne(where.eq('albumId', albumId));
    return doc != null;
  }

  @override
  Future<bool> saveAlbum({
    required String userId,
    required String albumId,
  }) async {
    final saved = await _connection.getCollection(DatabaseCollections.savedAlbums);
    final existing = await saved.findOne(
      where.eq('userId', userId).eq('albumId', albumId),
    );
    if (existing != null) {
      return false;
    }
    try {
      await saved.insertOne(<String, Object?>{
        'userId': userId,
        'albumId': albumId,
        'createdAt': DateTime.now().toUtc(),
      });
      return true;
    } catch (_) {
      final concurrent = await saved.findOne(
        where.eq('userId', userId).eq('albumId', albumId),
      );
      if (concurrent != null) return false;
      rethrow;
    }
  }

  @override
  Future<bool> removeSavedAlbum({
    required String userId,
    required String albumId,
  }) async {
    final saved = await _connection.getCollection(DatabaseCollections.savedAlbums);
    final result = await saved.deleteOne(
      where.eq('userId', userId).eq('albumId', albumId),
    );
    return result.nRemoved > 0;
  }

  @override
  Future<bool> toggleSavedAlbum({
    required String userId,
    required String albumId,
  }) async {
    final saved = await _connection.getCollection(DatabaseCollections.savedAlbums);
    final existing = await saved.findOne(
      where.eq('userId', userId).eq('albumId', albumId),
    );
    if (existing != null) {
      await saved.deleteOne(where.eq('userId', userId).eq('albumId', albumId));
      return false;
    }
    await saved.insertOne(<String, Object?>{
      'userId': userId,
      'albumId': albumId,
      'createdAt': DateTime.now().toUtc(),
    });
    return true;
  }

  @override
  Future<bool> artistExists(String artistId) async {
    final artists = await _connection.getCollection(DatabaseCollections.artists);
    final doc = await artists.findOne(where.eq('artistId', artistId));
    return doc != null;
  }

  @override
  Future<bool> toggleFollowedArtist({
    required String userId,
    required String artistId,
  }) async {
    final followed = await _connection.getCollection(
      DatabaseCollections.followedArtists,
    );
    final existing = await followed.findOne(
      where.eq('userId', userId).eq('artistId', artistId),
    );
    if (existing != null) {
      await followed.deleteOne(
        where.eq('userId', userId).eq('artistId', artistId),
      );
      return false;
    }
    await followed.insertOne(<String, Object?>{
      'userId': userId,
      'artistId': artistId,
      'createdAt': DateTime.now().toUtc(),
    });
    return true;
  }
}
