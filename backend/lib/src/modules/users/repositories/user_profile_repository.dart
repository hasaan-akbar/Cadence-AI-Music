import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../dto/update_profile_dto.dart';
import '../models/user_profile_model.dart';

/// Repository contract for strictly owner-scoped user profile reads,
/// real account statistics aggregation, and permitted profile updates.
abstract interface class UserProfileRepository {
  Future<UserProfileModel?> findProfileByUserId(String userId);

  Future<UserProfileModel?> updateProfile({
    required String userId,
    required UpdateProfileDto update,
  });
}

/// MongoDB implementation strictly scoping every lookup and aggregate query
/// to the verified authenticated `userId`.
class MongoUserProfileRepository implements UserProfileRepository {
  const MongoUserProfileRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<UserProfileModel?> findProfileByUserId(String userId) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final doc = await users.findOne(where.eq('userId', userId));
    if (doc == null) return null;

    final playlistsCol = await _connection.getCollection(DatabaseCollections.playlists);
    final likedCol = await _connection.getCollection(DatabaseCollections.likedTracks);
    final followedCol = await _connection.getCollection(
      DatabaseCollections.followedArtists,
    );
    final savedAlbumsCol = await _connection.getCollection(
      DatabaseCollections.savedAlbums,
    );
    final aiTasksCol = await _connection.getCollection(DatabaseCollections.aiTasks);
    final historyCol = await _connection.getCollection(
      DatabaseCollections.listeningHistory,
    );
    final subscriptionsCol = await _connection.getCollection(
      DatabaseCollections.subscriptions,
    );

    final playlistsCount = await playlistsCol.count(
      where.eq('ownerId', userId),
    );
    final likedTracksCount = await likedCol.count(where.eq('userId', userId));
    final followedArtistsCount = await followedCol.count(
      where.eq('userId', userId),
    );
    final savedAlbumsCount = await savedAlbumsCol.count(
      where.eq('userId', userId),
    );
    final aiTasksCount = await aiTasksCol.count(where.eq('userId', userId));

    final historyDocs = await historyCol
        .find(where.eq('userId', userId).sortBy('playedAt', descending: true))
        .toList();
    var totalSecondsListened = 0;
    for (final entry in historyDocs) {
      totalSecondsListened += _readInt(
        entry['durationPlayedSec'] ??
            entry['listenedSeconds'] ??
            entry['durationSeconds'],
      );
    }

    final playlistDocs = await playlistsCol
        .find(
          where
              .eq('ownerId', userId)
              .sortBy('updatedAt', descending: true)
              .limit(6),
        )
        .toList();
    final playlists = playlistDocs
        .map(_mapPlaylistPreview)
        .toList(growable: false);

    final aiTaskDocs = await aiTasksCol
        .find(
          where
              .eq('userId', userId)
              .sortBy('createdAt', descending: true)
              .limit(4),
        )
        .toList();

    final recentActivity = await _buildRecentActivity(
      playlistDocs: playlistDocs.take(4).toList(growable: false),
      aiTaskDocs: aiTaskDocs,
      historyDocs: historyDocs.take(4).toList(growable: false),
    );

    final activeSub = await subscriptionsCol.findOne(
      where.eq('userId', userId).eq('status', 'active'),
    );
    final planLabel = _resolvePlanLabel(doc, activeSub);

    final rawPrefs = doc['preferences'];
    final prefs = rawPrefs is Map
        ? Map<String, dynamic>.from(rawPrefs)
        : const <String, dynamic>{};
    final rawGenres = prefs['favoriteGenres'];
    final favoriteGenres = rawGenres is List
        ? rawGenres.whereType<String>().toList(growable: false)
        : const <String>[];

    final email = (doc['email'] as String?) ?? '';
    final displayName = (doc['displayName'] as String?) ?? '';
    final storedHandle = (doc['handle'] as String?)?.trim() ?? '';
    final handle = storedHandle.isNotEmpty
        ? storedHandle
        : deriveHandle(email: email, displayName: displayName, userId: userId);

    return UserProfileModel(
      userId: (doc['userId'] as String?) ?? userId,
      email: email,
      displayName: displayName,
      handle: handle,
      bio: (doc['bio'] as String?)?.trim().isEmpty ?? true
          ? null
          : (doc['bio'] as String).trim(),
      avatarUrl: (doc['avatarUrl'] as String?)?.trim().isEmpty ?? true
          ? null
          : (doc['avatarUrl'] as String).trim(),
      role: (doc['role'] as String?) ?? 'listener',
      accountStatus: (doc['accountStatus'] as String?) ?? 'active',
      isEmailVerified: (doc['isEmailVerified'] as bool?) ?? false,
      onboardingCompleted: (doc['onboardingCompleted'] as bool?) ?? false,
      planLabel: planLabel,
      favoriteGenres: favoriteGenres,
      stats: ProfileStatsModel(
        playlistsCount: playlistsCount,
        likedTracksCount: likedTracksCount,
        followedArtistsCount: followedArtistsCount,
        savedAlbumsCount: savedAlbumsCount,
        aiTasksCount: aiTasksCount,
        totalPlaysCount: historyDocs.length,
        totalMinutesListened: totalSecondsListened > 0
            ? (totalSecondsListened / 60).round()
            : 0,
      ),
      playlists: playlists,
      recentActivity: recentActivity,
      createdAt: _parseDate(doc['createdAt']),
      updatedAt: _parseDate(doc['updatedAt']),
    );
  }

  @override
  Future<UserProfileModel?> updateProfile({
    required String userId,
    required UpdateProfileDto update,
  }) async {
    final users = await _connection.getCollection(DatabaseCollections.users);
    final now = DateTime.now().toUtc();
    var modifier = modify.set('updatedAt', now);

    if (update.displayName != null) {
      modifier = modifier.set('displayName', update.displayName);
    }
    if (update.hasBio) {
      modifier = modifier.set('bio', update.bio);
    }
    if (update.hasAvatarUrl) {
      modifier = modifier.set('avatarUrl', update.avatarUrl);
    }
    if (update.hasAvatarMediaId) {
      modifier = modifier.set('avatarMediaId', update.avatarMediaId);
    }
    if (update.handle != null) {
      modifier = modifier.set('handle', update.handle);
    }
    if (update.favoriteGenres != null) {
      modifier = modifier.set(
        'preferences.favoriteGenres',
        update.favoriteGenres,
      );
    }

    final result = await users.updateOne(where.eq('userId', userId), modifier);
    if (result.nMatched == 0) {
      return null;
    }

    return findProfileByUserId(userId);
  }

  Future<List<ProfileActivityItem>> _buildRecentActivity({
    required List<Map<String, dynamic>> playlistDocs,
    required List<Map<String, dynamic>> aiTaskDocs,
    required List<Map<String, dynamic>> historyDocs,
  }) async {
    final items = <ProfileActivityItem>[];

    for (final doc in aiTaskDocs) {
      final taskId =
          (doc['taskId'] as String?) ?? (doc['_id']?.toString() ?? '');
      final prompt = (doc['prompt'] as String?)?.trim() ?? '';
      final type = (doc['taskType'] as String?) ?? 'AI Studio';
      final status = (doc['status'] as String?) ?? 'completed';
      items.add(
        ProfileActivityItem(
          id: 'ai_$taskId',
          kind: 'ai_studio',
          title: prompt.isNotEmpty ? prompt : 'AI Studio Session',
          subtitle: '$type • $status',
          timestamp: _parseDate(doc['updatedAt'] ?? doc['createdAt']),
        ),
      );
    }

    for (final doc in playlistDocs) {
      final playlistId =
          (doc['playlistId'] as String?) ?? (doc['id'] as String?) ?? '';
      final title = (doc['title'] as String?)?.trim() ?? 'Untitled Playlist';
      final rawTracks = doc['trackIds'];
      final trackCount = rawTracks is List
          ? rawTracks.length
          : _readInt(doc['trackCount']);
      items.add(
        ProfileActivityItem(
          id: 'pl_$playlistId',
          kind: 'playlist',
          title: title,
          subtitle:
              '$trackCount ${trackCount == 1 ? 'track' : 'tracks'} • Playlist',
          timestamp: _parseDate(doc['updatedAt'] ?? doc['createdAt']),
        ),
      );
    }

    if (historyDocs.isNotEmpty) {
      final trackIds = historyDocs
          .map((d) => d['trackId'])
          .whereType<String>()
          .where((id) => id.isNotEmpty)
          .toSet();
      final tracksById = <String, Map<String, dynamic>>{};
      if (trackIds.isNotEmpty) {
        final tracksCol = await _connection.getCollection(DatabaseCollections.tracks);
        final trackDocs = await tracksCol
            .find(where.oneFrom('trackId', trackIds.toList(growable: false)))
            .toList();
        for (final t in trackDocs) {
          final id = t['trackId'];
          if (id is String && id.isNotEmpty) {
            tracksById[id] = t;
          }
        }
      }

      for (var i = 0; i < historyDocs.length; i++) {
        final doc = historyDocs[i];
        final trackId = (doc['trackId'] as String?) ?? '';
        final track = tracksById[trackId];
        final title =
            (track?['title'] as String?) ??
            (doc['trackTitle'] as String?) ??
            'Track Playback';
        final artist =
            (track?['artistName'] as String?) ??
            (doc['artistName'] as String?) ??
            'Cadence Catalog';
        items.add(
          ProfileActivityItem(
            id: 'play_${trackId}_$i',
            kind: 'listening',
            title: title,
            subtitle: 'Listened • $artist',
            timestamp: _parseDate(doc['playedAt']),
          ),
        );
      }
    }

    items.sort((a, b) {
      final aMs = a.timestamp?.millisecondsSinceEpoch ?? 0;
      final bMs = b.timestamp?.millisecondsSinceEpoch ?? 0;
      return bMs.compareTo(aMs);
    });

    return items.take(6).toList(growable: false);
  }

  static ProfilePlaylistPreview _mapPlaylistPreview(Map<String, dynamic> doc) {
    final rawTracks = doc['trackIds'];
    final trackCount = rawTracks is List
        ? rawTracks.length
        : _readInt(doc['trackCount']);
    return ProfilePlaylistPreview(
      id: (doc['playlistId'] as String?) ?? (doc['id'] as String?) ?? '',
      title: (doc['title'] as String?) ?? 'Untitled Playlist',
      description: doc['description'] as String?,
      coverUrl: doc['coverUrl'] as String?,
      trackCount: trackCount,
      visibility: (doc['visibility'] as String?) ?? 'private',
      isAiGenerated: (doc['isAiGenerated'] as bool?) ?? false,
      updatedAt: _parseDate(doc['updatedAt'] ?? doc['createdAt']),
    );
  }

  static String _resolvePlanLabel(
    Map<String, dynamic> userDoc,
    Map<String, dynamic>? activeSub,
  ) {
    final subPlan = (activeSub?['planName'] ?? activeSub?['tier']) as String?;
    if (subPlan != null && subPlan.trim().isNotEmpty) {
      return subPlan.trim();
    }
    final entitlement = userDoc['entitlementRef'];
    if (entitlement is String && entitlement.trim().isNotEmpty) {
      return entitlement.trim();
    }
    return 'Free Listener';
  }

  static String deriveHandle({
    required String email,
    required String displayName,
    required String userId,
  }) {
    final localPart = email.contains('@') ? email.split('@').first : '';
    final source = localPart.trim().isNotEmpty
        ? localPart
        : (displayName.trim().isNotEmpty ? displayName : userId);
    final sanitized = source
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9._-]+'), '.')
        .replaceAll(RegExp(r'\.{2,}'), '.')
        .replaceAll(RegExp(r'^[._-]+|[._-]+$'), '');
    if (sanitized.length >= 3) {
      return sanitized.length > 30 ? sanitized.substring(0, 30) : sanitized;
    }
    final fallback = userId.toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9._-]+'),
      '',
    );
    return fallback.length >= 3 ? fallback : 'listener';
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }

  static int _readInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    if (raw is String) return int.tryParse(raw) ?? 0;
    return 0;
  }
}
