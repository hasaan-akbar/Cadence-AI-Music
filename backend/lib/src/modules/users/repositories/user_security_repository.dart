import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/user_security_model.dart';

/// Repository contract for strictly owner-scoped account security, session
/// management, data export, and account deletion in MongoDB
/// (SRS FR-AUTH-06, FR-SEC-01, FR-SEC-02, §12.1–12.4).
abstract interface class UserSecurityRepository {
  Future<SecurityAccountRecord?> findSecurityAccount(String userId);

  Future<List<ActiveSessionView>> listActiveSessions({
    required String userId,
    required String? currentSessionId,
  });

  Future<bool> revokeOwnedSession({
    required String userId,
    required String sessionId,
  });

  Future<int> revokeOtherSessions({
    required String userId,
    required String? keepSessionId,
  });

  Future<void> updatePasswordAndRevokeOthers({
    required String userId,
    required String newPasswordHash,
    required String? keepSessionId,
  });

  Future<AccountDataExportModel?> buildAccountDataExport(String userId);

  Future<int> clearListeningHistory(String userId);

  Future<int> clearSearchHistory(String userId);

  Future<void> deleteAccountAndUserData(String userId);
}

/// MongoDB implementation enforcing `userId` / `ownerId` isolation across all
/// security queries and mutations.
class MongoUserSecurityRepository implements UserSecurityRepository {
  const MongoUserSecurityRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<SecurityAccountRecord?> findSecurityAccount(String userId) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final doc = await users.findOne(where.eq('userId', userId));
    if (doc == null) return null;

    return SecurityAccountRecord(
      userId: (doc['userId'] as String?) ?? userId,
      email: (doc['email'] as String?) ?? '',
      passwordHash: (doc['passwordHash'] as String?) ?? '',
      accountStatus: (doc['accountStatus'] as String?) ?? 'active',
      isEmailVerified: (doc['isEmailVerified'] as bool?) ?? false,
      passwordUpdatedAt: _parseDate(doc['passwordUpdatedAt']),
      createdAt: _parseDate(doc['createdAt']),
    );
  }

  @override
  Future<List<ActiveSessionView>> listActiveSessions({
    required String userId,
    required String? currentSessionId,
  }) async {
    final now = DateTime.now().toUtc();
    final sessions = await _connection.getCollection(DatabaseCollections.sessions);
    final docs = await sessions
        .find(
          where
              .eq('userId', userId)
              .eq('revoked', false)
              .gt('expiresAt', now)
              .sortBy('createdAt', descending: true),
        )
        .toList();

    final views = <ActiveSessionView>[];
    for (final doc in docs) {
      final sessionId = (doc['sessionId'] as String?) ?? '';
      if (sessionId.isEmpty) continue;
      final createdAt = _parseDate(doc['createdAt']) ?? now;
      final expiresAt = _parseDate(doc['expiresAt']) ?? now;
      final isCurrent =
          currentSessionId != null && sessionId == currentSessionId;
      views.add(
        ActiveSessionView(
          sessionId: sessionId,
          isCurrent: isCurrent,
          createdAt: createdAt,
          expiresAt: expiresAt,
          label: (doc['deviceLabel'] as String?)?.trim().isNotEmpty == true
              ? (doc['deviceLabel'] as String).trim()
              : (isCurrent ? 'Current Session' : 'Authenticated Session'),
        ),
      );
    }

    views.sort((a, b) {
      if (a.isCurrent != b.isCurrent) return a.isCurrent ? -1 : 1;
      return b.createdAt.compareTo(a.createdAt);
    });
    return views;
  }

  @override
  Future<bool> revokeOwnedSession({
    required String userId,
    required String sessionId,
  }) async {
    final now = DateTime.now().toUtc();
    final sessions = await _connection.getCollection(DatabaseCollections.sessions);
    final result = await sessions.updateOne(
      where
          .eq('sessionId', sessionId)
          .eq('userId', userId)
          .eq('revoked', false),
      modify.set('revoked', true).set('revokedAt', now),
    );
    if (result.nMatched == 0) {
      return false;
    }

    final refreshTokens = await _connection.getCollection(
      DatabaseCollections.refreshTokens,
    );
    await refreshTokens.updateMany(
      where
          .eq('sessionId', sessionId)
          .eq('userId', userId)
          .eq('revoked', false),
      modify.set('revoked', true).set('revokedAt', now),
    );
    return true;
  }

  @override
  Future<int> revokeOtherSessions({
    required String userId,
    required String? keepSessionId,
  }) async {
    final now = DateTime.now().toUtc();
    final sessions = await _connection.getCollection(DatabaseCollections.sessions);
    var selector = where.eq('userId', userId).eq('revoked', false);
    if (keepSessionId != null && keepSessionId.isNotEmpty) {
      selector = selector.ne('sessionId', keepSessionId);
    }
    final result = await sessions.updateMany(
      selector,
      modify.set('revoked', true).set('revokedAt', now),
    );

    final refreshTokens = await _connection.getCollection(
      DatabaseCollections.refreshTokens,
    );
    var refreshSelector = where.eq('userId', userId).eq('revoked', false);
    if (keepSessionId != null && keepSessionId.isNotEmpty) {
      refreshSelector = refreshSelector.ne('sessionId', keepSessionId);
    }
    await refreshTokens.updateMany(
      refreshSelector,
      modify.set('revoked', true).set('revokedAt', now),
    );

    return result.nModified;
  }

  @override
  Future<void> updatePasswordAndRevokeOthers({
    required String userId,
    required String newPasswordHash,
    required String? keepSessionId,
  }) async {
    final now = DateTime.now().toUtc();
    final users = await _connection.getCollection(DatabaseCollections.users);
    await users.updateOne(
      where.eq('userId', userId),
      modify
          .set('passwordHash', newPasswordHash)
          .set('passwordUpdatedAt', now)
          .set('updatedAt', now),
    );

    await revokeOtherSessions(userId: userId, keepSessionId: keepSessionId);
  }

  @override
  Future<AccountDataExportModel?> buildAccountDataExport(String userId) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final userDoc = await users.findOne(where.eq('userId', userId));
    if (userDoc == null) return null;

    final playlistsDocs = await (await _connection.getCollection(
      DatabaseCollections.playlists,
    )).find(where.eq('ownerId', userId)).toList();
    final likedDocs = await (await _connection.getCollection(
      DatabaseCollections.likedTracks,
    )).find(where.eq('userId', userId)).toList();
    final savedAlbumDocs = await (await _connection.getCollection(
      DatabaseCollections.savedAlbums,
    )).find(where.eq('userId', userId)).toList();
    final followedDocs = await (await _connection.getCollection(
      DatabaseCollections.followedArtists,
    )).find(where.eq('userId', userId)).toList();
    final historyCount = await (await _connection.getCollection(
      DatabaseCollections.listeningHistory,
    )).count(where.eq('userId', userId));
    final aiTasksCount = await (await _connection.getCollection(
      DatabaseCollections.aiTasks,
    )).count(where.eq('userId', userId));
    final downloadsCount = await (await _connection.getCollection(
      DatabaseCollections.downloads,
    )).count(where.eq('userId', userId));

    final rawPrefs = userDoc['preferences'];
    final prefs = rawPrefs is Map
        ? Map<String, Object?>.from(rawPrefs)
        : <String, Object?>{};

    // Strictly sanitized user block: never includes passwordHash or internal IDs.
    final sanitizedUser = <String, Object?>{
      'userId': userDoc['userId'],
      'email': userDoc['email'],
      'displayName': userDoc['displayName'],
      'handle': userDoc['handle'],
      'bio': userDoc['bio'],
      'role': userDoc['role'] ?? 'listener',
      'isEmailVerified': userDoc['isEmailVerified'] ?? false,
      'createdAt': _parseDate(userDoc['createdAt'])?.toIso8601String(),
      'updatedAt': _parseDate(userDoc['updatedAt'])?.toIso8601String(),
    };

    final playlists = playlistsDocs
        .map(
          (doc) => <String, Object?>{
            'id': doc['playlistId'] ?? doc['id'],
            'title': doc['title'] ?? doc['name'],
            'visibility': doc['visibility'] ?? 'private',
            'trackIds': doc['trackIds'] is List ? doc['trackIds'] : const [],
          },
        )
        .toList(growable: false);

    final likedTrackIds = likedDocs
        .map((d) => d['trackId'])
        .whereType<String>()
        .toList(growable: false);
    final savedAlbumIds = savedAlbumDocs
        .map((d) => d['albumId'])
        .whereType<String>()
        .toList(growable: false);
    final followedArtistIds = followedDocs
        .map((d) => d['artistId'])
        .whereType<String>()
        .toList(growable: false);

    return AccountDataExportModel(
      exportedAt: DateTime.now().toUtc(),
      user: sanitizedUser,
      preferences: prefs,
      summary: <String, int>{
        'playlistsCount': playlists.length,
        'likedTracksCount': likedTrackIds.length,
        'savedAlbumsCount': savedAlbumIds.length,
        'followedArtistsCount': followedArtistIds.length,
        'listeningHistoryCount': historyCount,
        'aiTasksCount': aiTasksCount,
        'downloadsCount': downloadsCount,
      },
      playlists: playlists,
      likedTrackIds: likedTrackIds,
      savedAlbumIds: savedAlbumIds,
      followedArtistIds: followedArtistIds,
    );
  }

  @override
  Future<int> clearListeningHistory(String userId) async {
    final historyResult = await (await _connection.getCollection(
      DatabaseCollections.listeningHistory,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.listeningInsights,
    )).deleteMany(where.eq('userId', userId));
    return historyResult.nRemoved;
  }

  @override
  Future<int> clearSearchHistory(String userId) async {
    final searchResult = await (await _connection.getCollection(
      DatabaseCollections.recentSearches,
    )).deleteMany(where.eq('userId', userId));
    return searchResult.nRemoved;
  }

  @override
  Future<void> deleteAccountAndUserData(String userId) async {
    await (await _connection.getCollection(
      DatabaseCollections.sessions,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.refreshTokens,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.playlists,
    )).deleteMany(where.eq('ownerId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.likedTracks,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.savedAlbums,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.followedArtists,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.listeningHistory,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.recentSearches,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.aiTasks,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.assistantMessages,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.downloads,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.notifications,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.listeningInsights,
    )).deleteMany(where.eq('userId', userId));
    await (await _connection.getCollection(
      DatabaseCollections.users,
    )).deleteOne(where.eq('userId', userId));
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }
}
