import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../../security/input_guard.dart';
import '../../home/models/home_feed_model.dart';
import '../models/radio_station_record.dart';

/// Repository contract for AI Radio stations stored in MongoDB `radio_stations`
/// and playable tracks resolved from canonical `tracks` (SRS Screen 03, BR-001, BR-002).
abstract interface class RadioRepository {
  /// Returns public stations plus private custom stations owned by [userId].
  Future<List<RadioStationRecord>> fetchAccessibleStations({String? userId});

  Future<RadioStationRecord?> findStationById(String stationId);

  Future<RadioStationRecord> createStation(RadioStationRecord station);

  Future<bool> deleteStation({
    required String stationId,
    required String ownerId,
  });

  /// Resolves canonical playable tracks by ordered [trackIds].
  Future<List<CatalogTrackRecord>> findTracksByIds(List<String> trackIds);

  /// Searches canonical `tracks` matching keywords, artist, or BPM range to
  /// populate custom or dynamic station queues.
  Future<List<CatalogTrackRecord>> findTracksForStation({
    String? artistId,
    List<String> keywords = const <String>[],
    int? minBpm,
    int? maxBpm,
    int limit = 15,
  });
}

/// MongoDB implementation operating on `radio_stations` and `tracks`.
class MongoRadioRepository implements RadioRepository {
  const MongoRadioRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<RadioStationRecord>> fetchAccessibleStations({
    String? userId,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.radioStations,
    );
    final byId = <String, RadioStationRecord>{};

    if (userId != null && userId.isNotEmpty) {
      final ownedDocs = await collection
          .find(
            where.eq('ownerId', userId).sortBy('updatedAt', descending: true),
          )
          .toList();
      for (final doc in ownedDocs) {
        final record = RadioStationRecord.fromDocument(doc);
        if (record.stationId.isNotEmpty) {
          byId[record.stationId] = record;
        }
      }
    }

    final publicDocs = await collection
        .find(
          where
              .eq('visibility', 'public')
              .sortBy('updatedAt', descending: true),
        )
        .toList();
    for (final doc in publicDocs) {
      final record = RadioStationRecord.fromDocument(doc);
      if (record.stationId.isNotEmpty && !byId.containsKey(record.stationId)) {
        byId[record.stationId] = record;
      }
    }

    return byId.values.toList(growable: false);
  }

  @override
  Future<RadioStationRecord?> findStationById(String stationId) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.radioStations,
    );
    final doc = await collection.findOne(where.eq('stationId', stationId));
    if (doc == null) return null;
    return RadioStationRecord.fromDocument(doc);
  }

  @override
  Future<RadioStationRecord> createStation(RadioStationRecord station) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.radioStations,
    );
    await collection.insertOne(station.toDocument());
    return station;
  }

  @override
  Future<bool> deleteStation({
    required String stationId,
    required String ownerId,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.radioStations,
    );
    final result = await collection.deleteOne(
      where.eq('stationId', stationId).eq('ownerId', ownerId),
    );
    return result.nRemoved > 0;
  }

  @override
  Future<List<CatalogTrackRecord>> findTracksByIds(
    List<String> trackIds,
  ) async {
    if (trackIds.isEmpty) return const <CatalogTrackRecord>[];
    final collection = await _connection.getCollection(DatabaseCollections.tracks);
    final docs = await collection
        .find(where.oneFrom('trackId', trackIds))
        .toList();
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
  Future<List<CatalogTrackRecord>> findTracksForStation({
    String? artistId,
    List<String> keywords = const <String>[],
    int? minBpm,
    int? maxBpm,
    int limit = 15,
  }) async {
    final collection = await _connection.getCollection(DatabaseCollections.tracks);
    final filters = <Map<String, Object?>>[];

    if (artistId != null && artistId.trim().isNotEmpty) {
      filters.add(<String, Object?>{'artistId': artistId.trim()});
    }

    final cleanKeywords = keywords
        .map((k) => k.trim())
        .where((k) => k.length >= 2)
        .toList(growable: false);
    if (cleanKeywords.isNotEmpty) {
      final clauses = <Map<String, Object?>>[];
      for (final keyword in cleanKeywords.take(6)) {
        final pattern = <String, Object?>{
          r'$regex': InputGuard.escapeRegexLiteral(keyword, maxLength: 60),
          r'$options': 'i',
        };
        clauses.add(<String, Object?>{'title': pattern});
        clauses.add(<String, Object?>{'artistName': pattern});
        clauses.add(<String, Object?>{'genres': pattern});
        clauses.add(<String, Object?>{'moods': pattern});
        clauses.add(<String, Object?>{'tags': pattern});
        clauses.add(<String, Object?>{'categories': pattern});
      }
      filters.add(<String, Object?>{r'$or': clauses});
    }

    if (minBpm != null || maxBpm != null) {
      filters.add(<String, Object?>{
        'bpm': <String, Object?>{r'$gte': ?minBpm, r'$lte': ?maxBpm},
      });
    }

    final selector = filters.isEmpty
        ? <String, Object?>{}
        : (filters.length == 1
              ? filters.first
              : <String, Object?>{r'$and': filters});

    var docs = await collection.find(selector).take(limit).toList();

    // If strict keyword+BPM filter matched nothing, relax BPM constraint first
    // while keeping keyword/artist grounding.
    if (docs.isEmpty &&
        (minBpm != null || maxBpm != null) &&
        cleanKeywords.isNotEmpty) {
      final keywordOnly = filters.firstWhere(
        (f) => f.containsKey(r'$or'),
        orElse: () => <String, Object?>{},
      );
      if (keywordOnly.isNotEmpty) {
        docs = await collection.find(keywordOnly).take(limit).toList();
      }
    }

    return docs
        .map(CatalogTrackRecord.fromDocument)
        .where((t) => t.trackId.isNotEmpty)
        .toList(growable: false);
  }
}
