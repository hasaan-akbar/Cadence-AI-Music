import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../home/models/home_feed_model.dart';
import '../models/discovery_radar_model.dart';

/// Repository contract for reading catalog metadata and user signals required
/// by the Sonic Discovery Radar (`GET /api/v1/discovery/radar`).
abstract interface class DiscoveryRadarRepository {
  Future<List<CatalogTrackRecord>> fetchRadarCatalogTracks({
    bool onlyAiSynthesized = false,
    int? minBpm,
    int? maxBpm,
    int limit = 60,
  });

  Future<Map<String, RadarArtistProfileRecord>> fetchArtistsByIds(
    Iterable<String> artistIds,
  );

  Future<RadarUserPreferenceSnapshot> fetchUserPreferenceSnapshot(
    String userId,
  );

  Future<Set<String>> fetchLikedTrackIds(String userId);

  Future<List<CatalogTrackRecord>> fetchRecentlyPlayedTracks(
    String userId, {
    int limit = 12,
  });
}

/// MongoDB implementation reusing existing `tracks`, `artists`, `users`,
/// `liked_tracks`, and `listening_history` collections without duplication.
class MongoDiscoveryRadarRepository implements DiscoveryRadarRepository {
  const MongoDiscoveryRadarRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<CatalogTrackRecord>> fetchRadarCatalogTracks({
    bool onlyAiSynthesized = false,
    int? minBpm,
    int? maxBpm,
    int limit = 60,
  }) async {
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    var selector = where;
    if (onlyAiSynthesized) {
      selector = selector.eq('isAiSynthesized', true);
    }
    if (minBpm != null) {
      selector = selector.gte('bpm', minBpm);
    }
    if (maxBpm != null) {
      selector = selector.lte('bpm', maxBpm);
    }
    selector = selector.sortBy('trendingScore', descending: true).limit(limit);

    final docs = await tracks.find(selector).toList();
    return docs.map(CatalogTrackRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<Map<String, RadarArtistProfileRecord>> fetchArtistsByIds(
    Iterable<String> artistIds,
  ) async {
    final uniqueIds = artistIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (uniqueIds.isEmpty) {
      return const <String, RadarArtistProfileRecord>{};
    }

    final artists = await _connection.getCollection(DatabaseCollections.artists);
    final docs = await artists
        .find(where.oneFrom('artistId', uniqueIds))
        .toList();
    return <String, RadarArtistProfileRecord>{
      for (final doc in docs)
        if (doc['artistId'] is String && (doc['artistId'] as String).isNotEmpty)
          doc['artistId'] as String: RadarArtistProfileRecord.fromDocument(doc),
    };
  }

  @override
  Future<RadarUserPreferenceSnapshot> fetchUserPreferenceSnapshot(
    String userId,
  ) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final doc = await users.findOne(where.eq('userId', userId));
    if (doc == null) {
      return const RadarUserPreferenceSnapshot();
    }
    final prefs = doc['preferences'];
    if (prefs is! Map<String, dynamic>) {
      return const RadarUserPreferenceSnapshot();
    }
    final rawGenres = prefs['favoriteGenres'];
    final genres = rawGenres is List
        ? rawGenres.whereType<String>().toList(growable: false)
        : const <String>[];
    final language = (prefs['preferredLanguage'] as String?) ?? 'en';
    return RadarUserPreferenceSnapshot(
      favoriteGenres: genres,
      preferredLanguage: language,
    );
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
  Future<List<CatalogTrackRecord>> fetchRecentlyPlayedTracks(
    String userId, {
    int limit = 12,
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
}
