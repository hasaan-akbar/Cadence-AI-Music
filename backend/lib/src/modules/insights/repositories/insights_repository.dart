import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/insights_models.dart';

/// Repository contract for strictly user-scoped listening history queries and
/// aggregated snapshot persistence in MongoDB.
abstract interface class InsightsRepository {
  Future<List<ListeningEventRecord>> fetchUserListeningEvents({
    required String userId,
    DateTime? sinceUtc,
  });

  Future<Map<String, InsightsTrackMetadata>> fetchTracksByIds(
    Set<String> trackIds,
  );

  Future<Map<String, InsightsArtistMetadata>> fetchArtistsByIds(
    Set<String> artistIds,
  );

  Future<int> countUserLikedTracks(String userId);

  Future<List<InsightsPromptRecord>> fetchUserAiPrompts({
    required String userId,
    DateTime? sinceUtc,
  });

  Future<void> saveInsightsSnapshot(ListeningInsightsSnapshot snapshot);
}

/// MongoDB implementation strictly filtering every personal query by verified
/// JWT `userId` so no cross-user listening history is ever exposed.
class MongoInsightsRepository implements InsightsRepository {
  const MongoInsightsRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<ListeningEventRecord>> fetchUserListeningEvents({
    required String userId,
    DateTime? sinceUtc,
  }) async {
    final collection = _connection.collection(
      DatabaseCollections.listeningHistory,
    );
    var selector = where.eq('userId', userId);
    if (sinceUtc != null) {
      selector = selector.gte('playedAt', sinceUtc.toUtc());
    }
    selector = selector.sortBy('playedAt', descending: false);
    final docs = await collection.find(selector).toList();
    return docs.map(ListeningEventRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<Map<String, InsightsTrackMetadata>> fetchTracksByIds(
    Set<String> trackIds,
  ) async {
    if (trackIds.isEmpty) return const <String, InsightsTrackMetadata>{};
    final tracks = _connection.collection(DatabaseCollections.tracks);
    final docs = await tracks
        .find(where.oneFrom('trackId', trackIds.toList(growable: false)))
        .toList();
    return <String, InsightsTrackMetadata>{
      for (final doc in docs)
        if (doc['trackId'] is String && (doc['trackId'] as String).isNotEmpty)
          doc['trackId'] as String: InsightsTrackMetadata.fromDocument(doc),
    };
  }

  @override
  Future<Map<String, InsightsArtistMetadata>> fetchArtistsByIds(
    Set<String> artistIds,
  ) async {
    if (artistIds.isEmpty) return const <String, InsightsArtistMetadata>{};
    final artists = _connection.collection(DatabaseCollections.artists);
    final docs = await artists
        .find(where.oneFrom('artistId', artistIds.toList(growable: false)))
        .toList();
    return <String, InsightsArtistMetadata>{
      for (final doc in docs)
        if (doc['artistId'] is String && (doc['artistId'] as String).isNotEmpty)
          doc['artistId'] as String: InsightsArtistMetadata.fromDocument(doc),
    };
  }

  @override
  Future<int> countUserLikedTracks(String userId) async {
    final liked = _connection.collection(DatabaseCollections.likedTracks);
    return liked.count(where.eq('userId', userId));
  }

  @override
  Future<List<InsightsPromptRecord>> fetchUserAiPrompts({
    required String userId,
    DateTime? sinceUtc,
  }) async {
    final tasks = _connection.collection(DatabaseCollections.aiTasks);
    var selector = where.eq('userId', userId);
    if (sinceUtc != null) {
      selector = selector.gte('createdAt', sinceUtc.toUtc());
    }
    selector = selector.sortBy('createdAt', descending: true).limit(100);
    final docs = await tasks.find(selector).toList();
    return docs
        .map(InsightsPromptRecord.fromDocument)
        .where((record) => record.prompt.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<void> saveInsightsSnapshot(ListeningInsightsSnapshot snapshot) async {
    final collection = _connection.collection(
      DatabaseCollections.listeningInsights,
    );
    await collection.replaceOne(
      where.eq('userId', snapshot.userId).eq('period', snapshot.period),
      snapshot.toCacheDocument(),
      upsert: true,
    );
  }
}
