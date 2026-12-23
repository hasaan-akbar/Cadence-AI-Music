import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/personalization_models.dart';

/// Repository contract for storing and querying owner-scoped personalization
/// interaction events in MongoDB `personalization_events` (Phase 7.5).
abstract interface class PersonalizationRepository {
  /// Persists a batch of owner-scoped interaction events in a single write.
  Future<int> insertEvents(List<ListeningInteractionEvent> events);

  /// Fetches recent owner-scoped interaction events ordered newest-first.
  Future<List<ListeningInteractionEvent>> fetchEvents({
    required String userId,
    DateTime? sinceUtc,
    int limit = 500,
  });

  /// Permanently deletes all personalization events belonging strictly to [userId].
  Future<int> clearUserEvents(String userId);
}

/// MongoDB implementation enforcing strict `userId` isolation and batched
/// `insertMany` writes to avoid excessive database round-trips.
class MongoPersonalizationRepository implements PersonalizationRepository {
  const MongoPersonalizationRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<int> insertEvents(List<ListeningInteractionEvent> events) async {
    if (events.isEmpty) return 0;
    final collection = await _connection.getCollection(
      DatabaseCollections.personalizationEvents,
    );
    final docs = events.map((e) => e.toDocument()).toList(growable: false);
    await collection.insertMany(docs);
    return docs.length;
  }

  @override
  Future<List<ListeningInteractionEvent>> fetchEvents({
    required String userId,
    DateTime? sinceUtc,
    int limit = 500,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.personalizationEvents,
    );
    var selector = where.eq('userId', userId);
    if (sinceUtc != null) {
      selector = selector.gte('occurredAt', sinceUtc.toUtc());
    }
    final docs = await collection
        .find(selector.sortBy('occurredAt', descending: true).limit(limit))
        .toList();
    return docs
        .map(ListeningInteractionEvent.fromDocument)
        .toList(growable: false);
  }

  @override
  Future<int> clearUserEvents(String userId) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.personalizationEvents,
    );
    final result = await collection.deleteMany(where.eq('userId', userId));
    return result.nRemoved;
  }
}
