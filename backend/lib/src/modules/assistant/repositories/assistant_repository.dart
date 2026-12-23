import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../../security/input_guard.dart';
import '../models/assistant_message_model.dart';

/// Repository contract for persisting owner-scoped AI assistant conversation
/// history and reading canonical catalog tracks for grounded recommendations
/// (SRS FR-SEC-01, BR-002, BR-011).
abstract interface class AssistantRepository {
  /// Returns chronological conversation messages owned strictly by [userId],
  /// optionally filtered to a specific [conversationId].
  Future<List<AssistantMessageRecord>> fetchMessages({
    required String userId,
    int limit = 50,
    String? conversationId,
  });

  /// Finds existing messages persisted under ([userId], [idempotencyKey]) for
  /// BR-011 request deduplication.
  Future<List<AssistantMessageRecord>> findByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  });

  /// Finds a single message by [messageId] for ownership checks.
  Future<AssistantMessageRecord?> findMessageById(String messageId);

  /// Persists a message document into `assistant_messages`.
  Future<AssistantMessageRecord> saveMessage(AssistantMessageRecord message);

  /// Deletes a single owner-scoped message; returns `true` when deleted.
  Future<bool> deleteMessage({
    required String userId,
    required String messageId,
  });

  /// Deletes all conversation messages owned strictly by [userId], or only
  /// those belonging to [conversationId] when supplied.
  Future<int> clearUserMessages(String userId, {String? conversationId});

  /// Searches canonical `tracks` collection to ground AI proposals in real
  /// playable catalog entries.
  Future<List<AssistantTrackRecord>> searchCatalogTracks({
    List<String> keywords = const <String>[],
    int? minBpm,
    int? maxBpm,
    String? language,
    int limit = 6,
  });
}

/// MongoDB implementation enforcing strict `userId` isolation on
/// `assistant_messages` and read-only catalog grounding on `tracks`.
class MongoAssistantRepository implements AssistantRepository {
  const MongoAssistantRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<AssistantMessageRecord>> fetchMessages({
    required String userId,
    int limit = 50,
    String? conversationId,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantMessages,
    );
    var selector = where.eq('userId', userId);
    if (conversationId != null && conversationId.trim().isNotEmpty) {
      selector = selector.eq('conversationId', conversationId.trim());
    }
    final docs = await collection
        .find(selector.sortBy('createdAt', descending: true).limit(limit))
        .toList();
    final messages = docs
        .map(AssistantMessageRecord.fromDocument)
        .toList(growable: false);
    return messages.reversed.toList(growable: false);
  }

  @override
  Future<List<AssistantMessageRecord>> findByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantMessages,
    );
    final docs = await collection
        .find(
          where
              .eq('userId', userId)
              .eq('idempotencyKey', idempotencyKey)
              .sortBy('createdAt', descending: false),
        )
        .toList();
    return docs
        .map(AssistantMessageRecord.fromDocument)
        .toList(growable: false);
  }

  @override
  Future<AssistantMessageRecord?> findMessageById(String messageId) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantMessages,
    );
    final doc = await collection.findOne(where.eq('messageId', messageId));
    if (doc == null) return null;
    return AssistantMessageRecord.fromDocument(doc);
  }

  @override
  Future<AssistantMessageRecord> saveMessage(
    AssistantMessageRecord message,
  ) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantMessages,
    );
    await collection.insertOne(message.toDocument());
    return message;
  }

  @override
  Future<bool> deleteMessage({
    required String userId,
    required String messageId,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantMessages,
    );
    final result = await collection.deleteOne(
      where.eq('userId', userId).eq('messageId', messageId),
    );
    return result.nRemoved > 0;
  }

  @override
  Future<int> clearUserMessages(String userId, {String? conversationId}) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantMessages,
    );
    var selector = where.eq('userId', userId);
    if (conversationId != null && conversationId.trim().isNotEmpty) {
      selector = selector.eq('conversationId', conversationId.trim());
    }
    final result = await collection.deleteMany(selector);
    return result.nRemoved;
  }

  @override
  Future<List<AssistantTrackRecord>> searchCatalogTracks({
    List<String> keywords = const <String>[],
    int? minBpm,
    int? maxBpm,
    String? language,
    int limit = 6,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.tracks,
    );
    final filters = <Map<String, Object?>>[];

    final cleanKeywords = keywords
        .map((k) => k.trim())
        .where((k) => k.length >= 2)
        .toList(growable: false);

    if (cleanKeywords.isNotEmpty) {
      final keywordClauses = <Map<String, Object?>>[];
      for (final keyword in cleanKeywords.take(5)) {
        final pattern = <String, Object?>{
          r'$regex': InputGuard.escapeRegexLiteral(keyword, maxLength: 60),
          r'$options': 'i',
        };
        keywordClauses.add(<String, Object?>{'title': pattern});
        keywordClauses.add(<String, Object?>{'artistName': pattern});
        keywordClauses.add(<String, Object?>{'albumTitle': pattern});
        keywordClauses.add(<String, Object?>{'genres': pattern});
        keywordClauses.add(<String, Object?>{'moods': pattern});
        keywordClauses.add(<String, Object?>{'tags': pattern});
        keywordClauses.add(<String, Object?>{'categories': pattern});
      }
      filters.add(<String, Object?>{r'$or': keywordClauses});
    }

    if (minBpm != null || maxBpm != null) {
      filters.add(<String, Object?>{
        'bpm': <String, Object?>{r'$gte': ?minBpm, r'$lte': ?maxBpm},
      });
    }

    if (language != null && language.trim().isNotEmpty) {
      filters.add(<String, Object?>{
        'language': <String, Object?>{
          r'$regex': InputGuard.escapeRegexLiteral(
            language.trim(),
            maxLength: 32,
          ),
          r'$options': 'i',
        },
      });
    }

    final selector = filters.isEmpty
        ? <String, Object?>{}
        : (filters.length == 1
              ? filters.first
              : <String, Object?>{r'$and': filters});

    var docs = await collection.find(selector).take(limit).toList();

    // If strict keyword/BPM intersection returned nothing, fall back to top
    // trending catalog tracks so recommendations stay grounded in real records.
    if (docs.isEmpty && filters.isNotEmpty) {
      docs = await collection
          .find(where.sortBy('trendingScore', descending: true).limit(limit))
          .toList();
    }

    return docs.map(_trackFromDoc).toList(growable: false);
  }

  AssistantTrackRecord _trackFromDoc(Map<String, dynamic> doc) {
    final rawGenres = doc['genres'];
    return AssistantTrackRecord(
      trackId: (doc['trackId'] as String?) ?? '',
      title: (doc['title'] as String?) ?? '',
      artistId: (doc['artistId'] as String?) ?? '',
      artistName: (doc['artistName'] as String?) ?? 'Unknown Artist',
      albumId: doc['albumId'] as String?,
      albumTitle: doc['albumTitle'] as String?,
      audioUrl: (doc['audioUrl'] as String?) ?? '',
      artworkUrl: doc['artworkUrl'] as String?,
      durationSeconds: (doc['durationSeconds'] as num?)?.toInt() ?? 0,
      language: (doc['language'] as String?) ?? 'en',
      bpm: (doc['bpm'] as num?)?.toInt(),
      genres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
    );
  }
}
