import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/download_record_model.dart';

/// Repository contract for owner-scoped offline download metadata and canonical
/// track licensing lookup (SRS FR-DL-01, FR-DL-02).
abstract interface class DownloadsRepository {
  Future<List<DownloadRecordModel>> listUserDownloads(String userId);

  Future<DownloadRecordModel?> findUserDownload({
    required String userId,
    required String trackId,
  });

  Future<DownloadableTrackCandidate?> findTrackCandidate(String trackId);

  Future<List<DownloadableTrackCandidate>> listDownloadableCatalog({
    int limit = 25,
  });

  Future<DownloadRecordModel> upsertDownload(DownloadRecordModel record);

  Future<bool> deleteDownload({
    required String userId,
    required String trackId,
  });

  Future<int> clearUserDownloads(String userId);
}

/// MongoDB repository operating on canonical `tracks` and owner-scoped
/// `downloads` metadata collections.
class MongoDownloadsRepository implements DownloadsRepository {
  const MongoDownloadsRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<DownloadRecordModel>> listUserDownloads(String userId) async {
    final collection = await _connection.getCollection(DatabaseCollections.downloads);
    final docs = await collection
        .find(where.eq('userId', userId).sortBy('updatedAt', descending: true))
        .toList();
    return docs.map(DownloadRecordModel.fromDocument).toList(growable: false);
  }

  @override
  Future<DownloadRecordModel?> findUserDownload({
    required String userId,
    required String trackId,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.downloads);
    final doc = await collection.findOne(
      where.eq('userId', userId).eq('trackId', trackId),
    );
    if (doc == null) return null;
    return DownloadRecordModel.fromDocument(doc);
  }

  @override
  Future<DownloadableTrackCandidate?> findTrackCandidate(String trackId) async {
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final doc = await tracks.findOne(where.eq('trackId', trackId));
    if (doc == null) return null;
    return DownloadableTrackCandidate.fromTrackDocument(doc);
  }

  @override
  Future<List<DownloadableTrackCandidate>> listDownloadableCatalog({
    int limit = 25,
  }) async {
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final docs = await tracks
        .find(where.sortBy('trendingScore', descending: true).limit(limit))
        .toList();
    return docs
        .map(DownloadableTrackCandidate.fromTrackDocument)
        .where((candidate) => candidate.canDownloadOffline)
        .toList(growable: false);
  }

  @override
  Future<DownloadRecordModel> upsertDownload(DownloadRecordModel record) async {
    final collection = await _connection.getCollection(DatabaseCollections.downloads);
    await collection.replaceOne(
      where.eq('userId', record.userId).eq('trackId', record.trackId),
      record.toDocument(),
      upsert: true,
    );
    return record;
  }

  @override
  Future<bool> deleteDownload({
    required String userId,
    required String trackId,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.downloads);
    final result = await collection.deleteOne(
      where.eq('userId', userId).eq('trackId', trackId),
    );
    return result.nRemoved > 0;
  }

  @override
  Future<int> clearUserDownloads(String userId) async {
    final collection = await _connection.getCollection(DatabaseCollections.downloads);
    final result = await collection.deleteMany(where.eq('userId', userId));
    return result.nRemoved;
  }
}
