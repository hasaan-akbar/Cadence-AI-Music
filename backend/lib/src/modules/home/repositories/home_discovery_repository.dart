import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/home_feed_model.dart';

/// Repository contract for MongoDB Home Discovery catalogue and user activity.
abstract interface class HomeDiscoveryRepository {
  Future<List<CatalogTrackRecord>> fetchCatalogTracks({
    String? category,
    int limit = 40,
  });

  Future<CatalogTrackRecord?> findTrackById(String trackId);

  Future<List<String>> fetchUserFavoriteGenres(String userId);

  Future<List<CatalogTrackRecord>> fetchRecentlyPlayedTracks(
    String userId, {
    int limit = 10,
  });

  Future<Set<String>> fetchLikedTrackIds(String userId);

  Future<void> recordListeningHistory({
    required String userId,
    required String trackId,
    required int listenedSeconds,
    required String source,
  });

  /// Toggles like status for [trackId] and returns the resulting `isLiked` state.
  Future<bool> toggleTrackLike({
    required String userId,
    required String trackId,
  });
}

/// MongoDB implementation operating on `tracks`, `users`, `listening_history`,
/// and `liked_tracks`.
class MongoHomeDiscoveryRepository implements HomeDiscoveryRepository {
  const MongoHomeDiscoveryRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<CatalogTrackRecord>> fetchCatalogTracks({
    String? category,
    int limit = 40,
  }) async {
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    var selector = where.sortBy('trendingScore', descending: true).limit(limit);
    if (category != null &&
        category.isNotEmpty &&
        category.toLowerCase() != 'all') {
      selector = where
          .eq('categories', category)
          .sortBy('trendingScore', descending: true)
          .limit(limit);
    }

    final docs = await tracks.find(selector).toList();
    return docs.map(CatalogTrackRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<CatalogTrackRecord?> findTrackById(String trackId) async {
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final doc = await tracks.findOne(where.eq('trackId', trackId));
    if (doc == null) return null;
    return CatalogTrackRecord.fromDocument(doc);
  }

  @override
  Future<List<String>> fetchUserFavoriteGenres(String userId) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final doc = await users.findOne(where.eq('userId', userId));
    if (doc == null) return const <String>[];

    final prefs = doc['preferences'];
    if (prefs is! Map<String, dynamic>) return const <String>[];
    final rawGenres = prefs['favoriteGenres'];
    if (rawGenres is! List) return const <String>[];
    return rawGenres.whereType<String>().toList(growable: false);
  }

  @override
  Future<List<CatalogTrackRecord>> fetchRecentlyPlayedTracks(
    String userId, {
    int limit = 10,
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
    if (events.isEmpty) return const <CatalogTrackRecord>[];

    final orderedIds = <String>[];
    final seen = <String>{};
    for (final event in events) {
      final trackId = event['trackId'];
      if (trackId is String && trackId.isNotEmpty && seen.add(trackId)) {
        orderedIds.add(trackId);
        if (orderedIds.length >= limit) break;
      }
    }
    if (orderedIds.isEmpty) return const <CatalogTrackRecord>[];

    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final docs = await tracks
        .find(where.oneFrom('trackId', orderedIds))
        .toList();
    final byId = <String, CatalogTrackRecord>{
      for (final doc in docs)
        if (doc['trackId'] is String)
          doc['trackId'] as String: CatalogTrackRecord.fromDocument(doc),
    };

    return <CatalogTrackRecord>[
      for (final id in orderedIds)
        if (byId.containsKey(id)) byId[id]!,
    ];
  }

  @override
  Future<Set<String>> fetchLikedTrackIds(String userId) async {
    final liked = await _connection.getCollection(DatabaseCollections.likedTracks);
    final docs = await liked.find(where.eq('userId', userId)).toList();
    return docs
        .map((doc) => doc['trackId'])
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  @override
  Future<void> recordListeningHistory({
    required String userId,
    required String trackId,
    required int listenedSeconds,
    required String source,
  }) async {
    final now = DateTime.now().toUtc();
    final history = await _connection.getCollection(
      DatabaseCollections.listeningHistory,
    );
    await history.insertOne(<String, Object?>{
      'userId': userId,
      'trackId': trackId,
      'listenedSeconds': listenedSeconds,
      'source': source,
      'playedAt': now,
    });

    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    await tracks.updateOne(
      where.eq('trackId', trackId),
      modify.inc('playCount', 1).set('updatedAt', now),
    );
  }

  @override
  Future<bool> toggleTrackLike({
    required String userId,
    required String trackId,
  }) async {
    final liked = await _connection.getCollection(DatabaseCollections.likedTracks);
    final existing = await liked.findOne(
      where.eq('userId', userId).eq('trackId', trackId),
    );
    if (existing != null) {
      await liked.deleteOne(where.eq('userId', userId).eq('trackId', trackId));
      return false;
    }

    await liked.insertOne(<String, Object?>{
      'userId': userId,
      'trackId': trackId,
      'createdAt': DateTime.now().toUtc(),
    });
    return true;
  }
}
