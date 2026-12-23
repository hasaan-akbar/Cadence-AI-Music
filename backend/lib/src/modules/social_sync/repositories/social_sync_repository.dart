import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/social_sync_models.dart';

/// Repository contract for strictly authenticated, member-isolated private
/// Sonic Sync listening sessions, real member summaries, catalog track lookups,
/// personal sonic summaries, and owned playlists.
abstract interface class SocialSyncRepository {
  Future<List<SyncSessionRecord>> listActiveSessionsForUser(String userId);

  Future<SyncSessionRecord?> findSessionById(String sessionId);

  Future<SyncSessionRecord?> findActiveSessionByInviteCode(String inviteCode);

  Future<SyncSessionRecord> createSession(SyncSessionRecord record);

  Future<SyncSessionRecord> updateSession(SyncSessionRecord record);

  Future<List<SyncSessionMemberRecord>> fetchMembers({
    required List<String> userIds,
    required String hostUserId,
  });

  Future<SyncTrackSnapshot?> findTrackById(String trackId);

  Future<bool> isPlaylistAccessibleToUser({
    required String playlistId,
    required String userId,
  });

  Future<PersonalSonicSummaryRecord> computePersonalSonicSummary(String userId);

  Future<List<SyncablePlaylistRecord>> listUserPlaylists(String userId);
}

/// MongoDB implementation operating on `sync_sessions`, `users`, `tracks`,
/// `listening_history`, and `playlists`.
class MongoSocialSyncRepository implements SocialSyncRepository {
  const MongoSocialSyncRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<SyncSessionRecord>> listActiveSessionsForUser(
    String userId,
  ) async {
    final collection = await _connection.getCollection(DatabaseCollections.syncSessions);
    final docs = await collection
        .find(
          where
              .eq('memberIds', userId)
              .eq('status', 'active')
              .sortBy('updatedAt', descending: true)
              .limit(10),
        )
        .toList();
    return docs.map(SyncSessionRecord.fromDocument).toList(growable: false);
  }

  @override
  Future<SyncSessionRecord?> findSessionById(String sessionId) async {
    final collection = await _connection.getCollection(DatabaseCollections.syncSessions);
    final doc = await collection.findOne(where.eq('sessionId', sessionId));
    if (doc == null) return null;
    return SyncSessionRecord.fromDocument(doc);
  }

  @override
  Future<SyncSessionRecord?> findActiveSessionByInviteCode(
    String inviteCode,
  ) async {
    final collection = await _connection.getCollection(DatabaseCollections.syncSessions);
    final doc = await collection.findOne(
      where.eq('inviteCode', inviteCode).eq('status', 'active'),
    );
    if (doc == null) return null;
    return SyncSessionRecord.fromDocument(doc);
  }

  @override
  Future<SyncSessionRecord> createSession(SyncSessionRecord record) async {
    final collection = await _connection.getCollection(DatabaseCollections.syncSessions);
    await collection.insertOne(record.toDocument());
    return record;
  }

  @override
  Future<SyncSessionRecord> updateSession(SyncSessionRecord record) async {
    final collection = await _connection.getCollection(DatabaseCollections.syncSessions);
    await collection.updateOne(
      where.eq('sessionId', record.sessionId),
      modify
          .set('memberIds', record.memberIds)
          .set('status', record.status)
          .set('currentTrackId', record.currentTrackId)
          .set('positionSeconds', record.positionSeconds)
          .set('isPlaying', record.isPlaying)
          .set('updatedAt', record.updatedAt.toUtc()),
    );
    return record;
  }

  @override
  Future<List<SyncSessionMemberRecord>> fetchMembers({
    required List<String> userIds,
    required String hostUserId,
  }) async {
    if (userIds.isEmpty) return const <SyncSessionMemberRecord>[];
    final users = await _connection.getCollection(DatabaseCollections.users);
    final docs = await users.find(where.oneFrom('userId', userIds)).toList();
    final byId = <String, Map<String, dynamic>>{
      for (final d in docs)
        if (d['userId'] is String) d['userId'] as String: d,
    };
    return userIds
        .map((uid) {
          final doc = byId[uid];
          final name =
              (doc?['displayName'] as String?)?.trim().isNotEmpty == true
              ? (doc!['displayName'] as String).trim()
              : 'Cadence Listener';
          final avatar =
              (doc?['avatarUrl'] as String?) ?? (doc?['photoURL'] as String?);
          return SyncSessionMemberRecord(
            userId: uid,
            displayName: name,
            avatarUrl: avatar,
            isHost: uid == hostUserId,
          );
        })
        .toList(growable: false);
  }

  @override
  Future<SyncTrackSnapshot?> findTrackById(String trackId) async {
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final doc = await tracks.findOne(where.eq('trackId', trackId));
    if (doc == null) return null;
    return SyncTrackSnapshot(
      trackId: (doc['trackId'] as String?) ?? trackId,
      title: (doc['title'] as String?) ?? 'Untitled Track',
      artistId: (doc['artistId'] as String?) ?? '',
      artistName: (doc['artistName'] as String?) ?? 'Unknown Artist',
      audioUrl: (doc['audioUrl'] as String?) ?? '',
      durationSeconds: (doc['durationSeconds'] as num?)?.round() ?? 0,
      artworkUrl:
          (doc['artworkUrl'] as String?) ?? (doc['artworkRef'] as String?),
    );
  }

  @override
  Future<bool> isPlaylistAccessibleToUser({
    required String playlistId,
    required String userId,
  }) async {
    final playlists = await _connection.getCollection(DatabaseCollections.playlists);
    final doc = await playlists.findOne(where.eq('playlistId', playlistId));
    if (doc == null) return false;
    final ownerId = doc['ownerId'] as String?;
    final visibility = (doc['visibility'] as String?)?.toLowerCase();
    return ownerId == userId || visibility == 'public';
  }

  @override
  Future<PersonalSonicSummaryRecord> computePersonalSonicSummary(
    String userId,
  ) async {
    final history = await _connection.getCollection(
      DatabaseCollections.listeningHistory,
    );
    final events = await history
        .find(
          where
              .eq('userId', userId)
              .sortBy('playedAt', descending: true)
              .limit(100),
        )
        .toList();
    if (events.isEmpty) {
      return const PersonalSonicSummaryRecord(totalPlays: 0);
    }

    final trackIds = events
        .map((e) => e['trackId'])
        .whereType<String>()
        .toSet()
        .toList();
    final tracks = await _connection.getCollection(DatabaseCollections.tracks);
    final trackDocs = trackIds.isEmpty
        ? const <Map<String, dynamic>>[]
        : await tracks.find(where.oneFrom('trackId', trackIds)).toList();

    final genreCounts = <String, int>{};
    var bpmSum = 0;
    var bpmCount = 0;
    for (final t in trackDocs) {
      final bpm = t['bpm'];
      if (bpm is num && bpm > 0) {
        bpmSum += bpm.round();
        bpmCount++;
      }
      final genres = t['genres'];
      if (genres is List) {
        for (final g in genres.whereType<String>()) {
          final clean = g.trim();
          if (clean.isNotEmpty) {
            genreCounts[clean] = (genreCounts[clean] ?? 0) + 1;
          }
        }
      }
    }

    String? topGenre;
    var bestCount = 0;
    for (final entry in genreCounts.entries) {
      if (entry.value > bestCount) {
        bestCount = entry.value;
        topGenre = entry.key;
      }
    }

    return PersonalSonicSummaryRecord(
      totalPlays: events.length,
      topGenre: topGenre,
      averageBpm: bpmCount > 0 ? (bpmSum / bpmCount).round() : null,
      uniqueTrackCount: trackIds.length,
    );
  }

  @override
  Future<List<SyncablePlaylistRecord>> listUserPlaylists(String userId) async {
    final playlists = await _connection.getCollection(DatabaseCollections.playlists);
    final docs = await playlists
        .find(
          where
              .eq('ownerId', userId)
              .sortBy('updatedAt', descending: true)
              .limit(10),
        )
        .toList();
    return docs
        .map((doc) {
          final trackIds = doc['trackIds'];
          return SyncablePlaylistRecord(
            playlistId: (doc['playlistId'] as String?) ?? '',
            name: (doc['name'] as String?) ?? 'Untitled Playlist',
            trackCount: trackIds is List ? trackIds.length : 0,
            visibility: (doc['visibility'] as String?) ?? 'private',
          );
        })
        .toList(growable: false);
  }
}
