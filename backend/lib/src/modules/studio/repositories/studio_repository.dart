import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../home/models/home_feed_model.dart';
import '../models/studio_task_record.dart';

/// Repository contract for AI Studio tasks (`ai_tasks`), user acoustic taste
/// computation (`listening_history` + `liked_tracks` + `tracks`), and hidden
/// gem lookup (`tracks`).
abstract interface class StudioRepository {
  Future<List<StudioTaskRecord>> fetchUserTasks({
    required String userId,
    int limit = 20,
  });

  Future<StudioTaskRecord?> findTaskById(String taskId);

  Future<StudioTaskRecord?> findByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  });

  Future<StudioTaskRecord> saveTask(StudioTaskRecord task);

  Future<StudioTaskRecord> updateTask(StudioTaskRecord task);

  Future<bool> deleteTask({required String taskId, required String userId});

  Future<CatalogTrackRecord?> findTrackById(String trackId);

  /// Returns canonical playable catalog tracks available for stem isolation.
  Future<List<CatalogTrackRecord>> fetchSelectableTracks({int limit = 12});

  /// Returns a real playable canonical catalog track for the Studio Hidden Gem
  /// discovery slot (or `null` when catalog is empty).
  Future<CatalogTrackRecord?> findHiddenGemTrack();

  /// Returns real canonical tracks recently played or liked by [userId] to
  /// compute an honest Acoustic Taste Profile (empty when user has no history).
  Future<List<CatalogTrackRecord>> fetchUserTasteSampleTracks(
    String userId, {
    int limit = 30,
  });
}

/// MongoDB implementation operating on `ai_tasks`, `tracks`, `liked_tracks`,
/// and `listening_history`.
class MongoStudioRepository implements StudioRepository {
  const MongoStudioRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<StudioTaskRecord>> fetchUserTasks({
    required String userId,
    int limit = 20,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.aiTasks);
    final docs = await collection
        .find(
          where
              .eq('userId', userId)
              .sortBy('updatedAt', descending: true)
              .limit(limit),
        )
        .toList();
    return docs.map(StudioTaskRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<StudioTaskRecord?> findTaskById(String taskId) async {
    final collection = await _connection.getCollection(DatabaseCollections.aiTasks);
    final doc = await collection.findOne(where.eq('taskId', taskId));
    if (doc == null) return null;
    return StudioTaskRecord.fromDocument(doc);
  }

  @override
  Future<StudioTaskRecord?> findByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.aiTasks);
    final doc = await collection.findOne(
      where.eq('userId', userId).eq('idempotencyKey', idempotencyKey),
    );
    if (doc == null) return null;
    return StudioTaskRecord.fromDocument(doc);
  }

  @override
  Future<StudioTaskRecord> saveTask(StudioTaskRecord task) async {
    final collection = await _connection.getCollection(DatabaseCollections.aiTasks);
    await collection.insertOne(task.toDocument());
    return task;
  }

  @override
  Future<StudioTaskRecord> updateTask(StudioTaskRecord task) async {
    final collection = await _connection.getCollection(DatabaseCollections.aiTasks);
    await collection.replaceOne(
      where.eq('taskId', task.taskId).eq('userId', task.userId),
      task.toDocument(),
      upsert: true,
    );
    return task;
  }

  @override
  Future<bool> deleteTask({
    required String taskId,
    required String userId,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.aiTasks);
    final result = await collection.deleteOne(
      where.eq('taskId', taskId).eq('userId', userId),
    );
    return result.nRemoved > 0;
  }

  @override
  Future<CatalogTrackRecord?> findTrackById(String trackId) async {
    final collection = await _connection.getCollection(DatabaseCollections.tracks);
    final doc = await collection.findOne(where.eq('trackId', trackId));
    if (doc == null) return null;
    return CatalogTrackRecord.fromDocument(doc);
  }

  @override
  Future<List<CatalogTrackRecord>> fetchSelectableTracks({
    int limit = 12,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.tracks);
    final docs = await collection
        .find(where.sortBy('trendingScore', descending: true).limit(limit))
        .toList();
    return docs
        .map(CatalogTrackRecord.fromDocument)
        .where((t) => t.trackId.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<CatalogTrackRecord?> findHiddenGemTrack() async {
    final collection = await _connection.getCollection(DatabaseCollections.tracks);
    final docs = await collection
        .find(
          where
              .eq('isFeatured', false)
              .sortBy('trendingScore', descending: true)
              .limit(1),
        )
        .toList();
    if (docs.isNotEmpty) {
      return CatalogTrackRecord.fromDocument(docs.first);
    }
    final fallback = await collection
        .find(where.sortBy('trendingScore', descending: true).limit(1))
        .toList();
    if (fallback.isEmpty) return null;
    return CatalogTrackRecord.fromDocument(fallback.first);
  }

  @override
  Future<List<CatalogTrackRecord>> fetchUserTasteSampleTracks(
    String userId, {
    int limit = 30,
  }) async {
    final trackIds = <String>{};

    final historyCollection = await _connection.getCollection(
      DatabaseCollections.listeningHistory,
    );
    final historyDocs = await historyCollection
        .find(
          where
              .eq('userId', userId)
              .sortBy('playedAt', descending: true)
              .limit(limit),
        )
        .toList();
    for (final doc in historyDocs) {
      final id = doc['trackId'];
      if (id is String && id.isNotEmpty) {
        trackIds.add(id);
      }
    }

    final likedCollection = await _connection.getCollection(
      DatabaseCollections.likedTracks,
    );
    final likedDocs = await likedCollection
        .find(where.eq('userId', userId).limit(limit))
        .toList();
    for (final doc in likedDocs) {
      final id = doc['trackId'];
      if (id is String && id.isNotEmpty) {
        trackIds.add(id);
      }
    }

    if (trackIds.isEmpty) return const <CatalogTrackRecord>[];

    final tracksCollection = await _connection.getCollection(DatabaseCollections.tracks);
    final trackDocs = await tracksCollection
        .find(where.oneFrom('trackId', trackIds.take(limit).toList()))
        .toList();
    return trackDocs
        .map(CatalogTrackRecord.fromDocument)
        .where((t) => t.trackId.isNotEmpty)
        .toList(growable: false);
  }
}
