import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/lyrics_record_model.dart';

/// Repository contract for canonical and owner-scoped user lyrics stored in
/// MongoDB `lyrics` (SRS FR-LYR-01..11, BR-001).
abstract interface class LyricsRepository {
  /// Returns the latest personal lyrics version for ([trackId], [userId]), or
  /// `null` if the user has not saved a custom version.
  Future<LyricsRecord?> findUserLyrics({
    required String trackId,
    required String userId,
  });

  /// Returns the canonical public lyrics record (`ownerId == null`) for
  /// [trackId], or `null` when unavailable.
  Future<LyricsRecord?> findCanonicalLyrics(String trackId);

  /// Inserts a new user-owned lyrics version without overwriting canonical
  /// track lyrics.
  Future<LyricsRecord> saveLyricsVersion(LyricsRecord record);

  /// Lists all personal lyric versions saved by [userId] for [trackId],
  /// newest first.
  Future<List<LyricsRecord>> listUserVersions({
    required String trackId,
    required String userId,
  });

  /// Finds a single lyrics document by [lyricsId].
  Future<LyricsRecord?> findByLyricsId(String lyricsId);

  /// Replaces an owner-scoped personal lyrics version document in MongoDB.
  Future<LyricsRecord?> updatePersonalVersion(LyricsRecord record);

  /// Updates the display name of an owner-scoped personal lyrics version.
  Future<LyricsRecord?> renamePersonalVersion({
    required String lyricsId,
    required String ownerId,
    required String versionName,
    required DateTime updatedAt,
  });

  /// Deletes an owner-scoped personal lyrics version; returns `true` if deleted.
  Future<bool> deletePersonalVersion({
    required String lyricsId,
    required String ownerId,
  });
}

/// MongoDB implementation enforcing strict owner scoping for personal versions.
class MongoLyricsRepository implements LyricsRepository {
  const MongoLyricsRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<LyricsRecord?> findUserLyrics({
    required String trackId,
    required String userId,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final docs = await collection
        .find(
          where
              .eq('trackId', trackId)
              .eq('ownerId', userId)
              .sortBy('updatedAt', descending: true)
              .limit(1),
        )
        .toList();
    if (docs.isEmpty) return null;
    return LyricsRecord.fromDocument(docs.first);
  }

  @override
  Future<LyricsRecord?> findCanonicalLyrics(String trackId) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final docs = await collection
        .find(
          where
              .eq('trackId', trackId)
              .eq('ownerId', null)
              .sortBy('updatedAt', descending: true)
              .limit(1),
        )
        .toList();
    if (docs.isEmpty) return null;
    return LyricsRecord.fromDocument(docs.first);
  }

  @override
  Future<LyricsRecord> saveLyricsVersion(LyricsRecord record) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    await collection.insertOne(record.toDocument());
    return record;
  }

  @override
  Future<List<LyricsRecord>> listUserVersions({
    required String trackId,
    required String userId,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final docs = await collection
        .find(
          where
              .eq('trackId', trackId)
              .eq('ownerId', userId)
              .sortBy('versionNumber', descending: true),
        )
        .toList();
    return docs.map(LyricsRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<LyricsRecord?> findByLyricsId(String lyricsId) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final doc = await collection.findOne(where.eq('lyricsId', lyricsId));
    if (doc == null) return null;
    return LyricsRecord.fromDocument(doc);
  }

  @override
  Future<LyricsRecord?> updatePersonalVersion(LyricsRecord record) async {
    final ownerId = record.ownerId;
    if (ownerId == null || ownerId.isEmpty) return null;
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final existing = await collection.findOne(
      where.eq('lyricsId', record.lyricsId).eq('ownerId', ownerId),
    );
    if (existing == null) return null;
    final doc = record.toDocument();
    await collection.replaceOne(
      where.eq('lyricsId', record.lyricsId).eq('ownerId', ownerId),
      doc,
    );
    return record;
  }

  @override
  Future<LyricsRecord?> renamePersonalVersion({
    required String lyricsId,
    required String ownerId,
    required String versionName,
    required DateTime updatedAt,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final existing = await collection.findOne(
      where.eq('lyricsId', lyricsId).eq('ownerId', ownerId),
    );
    if (existing == null) return null;
    final updatedDoc = Map<String, dynamic>.from(existing)
      ..['versionName'] = versionName
      ..['updatedAt'] = updatedAt.toUtc().toIso8601String();
    await collection.replaceOne(
      where.eq('lyricsId', lyricsId).eq('ownerId', ownerId),
      updatedDoc,
    );
    return LyricsRecord.fromDocument(updatedDoc);
  }

  @override
  Future<bool> deletePersonalVersion({
    required String lyricsId,
    required String ownerId,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.lyrics);
    final existing = await collection.findOne(
      where.eq('lyricsId', lyricsId).eq('ownerId', ownerId),
    );
    if (existing == null) return false;
    await collection.deleteOne(
      where.eq('lyricsId', lyricsId).eq('ownerId', ownerId),
    );
    return true;
  }
}
