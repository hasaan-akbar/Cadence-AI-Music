import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../models/assistant_conversation_model.dart';

/// Repository contract for persisting owner-scoped AI assistant conversation
/// threads in MongoDB `assistant_conversations` (Phase 7.1, SRS FR-SEC-01).
abstract interface class AssistantConversationRepository {
  Future<List<AssistantConversationRecord>> listConversations({
    required String userId,
    int limit = 20,
    bool includeArchived = false,
  });

  Future<AssistantConversationRecord?> findConversationById(
    String conversationId,
  );

  Future<AssistantConversationRecord> createConversation(
    AssistantConversationRecord conversation,
  );

  Future<AssistantConversationRecord?> updateConversation({
    required String userId,
    required String conversationId,
    String? title,
    bool? isArchived,
    String? lastMessagePreview,
    int? messageCountDelta,
    String? activeContextSummary,
    DateTime? updatedAt,
  });

  Future<bool> deleteConversation({
    required String userId,
    required String conversationId,
  });
}

/// Aggregated read-only listening signals collected for a user across
/// `liked_tracks`, `followed_artists`, `listening_history`, and `playlists`.
class UserListeningSignals {
  const UserListeningSignals({
    this.likedTrackIds = const <String>[],
    this.followedArtistIds = const <String>[],
    this.followedArtistNames = const <String>[],
    this.recentTrackIds = const <String>[],
    this.recentArtistNames = const <String>[],
    this.completedTrackIds = const <String>[],
    this.skippedTrackIds = const <String>[],
    this.playlistTrackIds = const <String>[],
  });

  final List<String> likedTrackIds;
  final List<String> followedArtistIds;
  final List<String> followedArtistNames;
  final List<String> recentTrackIds;
  final List<String> recentArtistNames;
  final List<String> completedTrackIds;
  final List<String> skippedTrackIds;
  final List<String> playlistTrackIds;
}

/// Optional read-only source of user listening signals reused by
/// [UserPreferenceContextService] when personalization is enabled.
abstract interface class AssistantUserSignalsRepository {
  Future<List<String>> fetchLikedTrackIds(String userId, {int limit = 50});

  Future<List<String>> fetchRecentArtistNames(String userId, {int limit = 10});

  /// Fetches consolidated Phase 7.3 listening signals (likes, followed artists,
  /// completed/skipped/recent history, and playlist track IDs) in one pass.
  Future<UserListeningSignals> fetchUserListeningSignals(
    String userId, {
    bool includeListeningHistory = true,
  });
}

/// Optional persistence contract for storing generated recommendation snapshots
/// per user and category in MongoDB `recommendation_snapshots` (Phase 7.3).
abstract interface class RecommendationSnapshotRepository {
  Future<void> saveSnapshot({
    required String userId,
    required String category,
    required List<String> trackIds,
    required String strategy,
    required DateTime generatedAt,
  });
}

/// MongoDB implementation enforcing strict `userId` isolation on
/// `assistant_conversations` and `recommendation_snapshots`.
class MongoAssistantConversationRepository
    implements
        AssistantConversationRepository,
        AssistantUserSignalsRepository,
        RecommendationSnapshotRepository {
  const MongoAssistantConversationRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<List<AssistantConversationRecord>> listConversations({
    required String userId,
    int limit = 20,
    bool includeArchived = false,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantConversations,
    );
    var selector = where.eq('userId', userId);
    if (!includeArchived) {
      selector = selector.ne('isArchived', true);
    }
    final docs = await collection
        .find(selector.sortBy('updatedAt', descending: true).limit(limit))
        .toList();
    return docs
        .map(AssistantConversationRecord.fromDocument)
        .toList(growable: false);
  }

  @override
  Future<AssistantConversationRecord?> findConversationById(
    String conversationId,
  ) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantConversations,
    );
    final doc = await collection.findOne(
      where.eq('conversationId', conversationId),
    );
    if (doc == null) return null;
    return AssistantConversationRecord.fromDocument(doc);
  }

  @override
  Future<AssistantConversationRecord> createConversation(
    AssistantConversationRecord conversation,
  ) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantConversations,
    );
    await collection.insertOne(conversation.toDocument());
    return conversation;
  }

  @override
  Future<AssistantConversationRecord?> updateConversation({
    required String userId,
    required String conversationId,
    String? title,
    bool? isArchived,
    String? lastMessagePreview,
    int? messageCountDelta,
    String? activeContextSummary,
    DateTime? updatedAt,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantConversations,
    );
    var modifier = modify.set(
      'updatedAt',
      (updatedAt ?? DateTime.now().toUtc()).toUtc(),
    );
    if (title != null) {
      modifier = modifier.set('title', title);
    }
    if (isArchived != null) {
      modifier = modifier.set('isArchived', isArchived);
    }
    if (lastMessagePreview != null) {
      modifier = modifier.set('lastMessagePreview', lastMessagePreview);
    }
    if (activeContextSummary != null) {
      modifier = modifier.set('activeContextSummary', activeContextSummary);
    }
    if (messageCountDelta != null && messageCountDelta != 0) {
      modifier = modifier.inc('messageCount', messageCountDelta);
    }

    final result = await collection.updateOne(
      where.eq('userId', userId).eq('conversationId', conversationId),
      modifier,
    );
    if (result.nMatched == 0) return null;
    return findConversationById(conversationId);
  }

  @override
  Future<bool> deleteConversation({
    required String userId,
    required String conversationId,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.assistantConversations,
    );
    final result = await collection.deleteOne(
      where.eq('userId', userId).eq('conversationId', conversationId),
    );
    return result.nRemoved > 0;
  }

  @override
  Future<List<String>> fetchLikedTrackIds(
    String userId, {
    int limit = 50,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.likedTracks,
    );
    final docs = await collection
        .find(
          where
              .eq('userId', userId)
              .sortBy('createdAt', descending: true)
              .limit(limit),
        )
        .toList();
    return docs
        .map((doc) => doc['trackId'])
        .whereType<String>()
        .where((id) => id.trim().isNotEmpty)
        .toList(growable: false);
  }

  @override
  Future<List<String>> fetchRecentArtistNames(
    String userId, {
    int limit = 10,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.listeningHistory,
    );
    final docs = await collection
        .find(
          where
              .eq('userId', userId)
              .sortBy('playedAt', descending: true)
              .limit(limit * 2),
        )
        .toList();
    final artists = <String>[];
    for (final doc in docs) {
      final raw = doc['artistName'];
      if (raw is String && raw.trim().isNotEmpty) {
        final clean = raw.trim();
        if (!artists.any((a) => a.toLowerCase() == clean.toLowerCase())) {
          artists.add(clean);
          if (artists.length >= limit) break;
        }
      }
    }
    return List<String>.unmodifiable(artists);
  }

  @override
  Future<UserListeningSignals> fetchUserListeningSignals(
    String userId, {
    bool includeListeningHistory = true,
  }) async {
    final likedIds = await fetchLikedTrackIds(userId, limit: 50);

    // Followed artists
    final followedCol = await _connection.getCollection(
      DatabaseCollections.followedArtists,
    );
    final followedDocs = await followedCol
        .find(
          where
              .eq('userId', userId)
              .sortBy('createdAt', descending: true)
              .limit(30),
        )
        .toList();
    final followedArtistIds = followedDocs
        .map((d) => d['artistId'])
        .whereType<String>()
        .where((id) => id.trim().isNotEmpty)
        .toList(growable: false);
    final followedArtistNames = followedDocs
        .map((d) => d['artistName'])
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);

    // User-created playlists -> extract trackIds
    final playlistsCol = await _connection.getCollection(
      DatabaseCollections.playlists,
    );
    final playlistDocs = await playlistsCol
        .find(
          where
              .eq('ownerId', userId)
              .sortBy('updatedAt', descending: true)
              .limit(15),
        )
        .toList();
    final playlistTrackIds = <String>[];
    for (final doc in playlistDocs) {
      final rawIds = doc['trackIds'];
      if (rawIds is List) {
        for (final id in rawIds.whereType<String>()) {
          final clean = id.trim();
          if (clean.isNotEmpty && !playlistTrackIds.contains(clean)) {
            playlistTrackIds.add(clean);
            if (playlistTrackIds.length >= 80) break;
          }
        }
      }
      if (playlistTrackIds.length >= 80) break;
    }

    // Listening history (recent, completed, skipped)
    final recentTrackIds = <String>[];
    final recentArtists = <String>[];
    final completedTrackIds = <String>[];
    final skippedTrackIds = <String>[];

    if (includeListeningHistory) {
      final historyCol = await _connection.getCollection(
        DatabaseCollections.listeningHistory,
      );
      final historyDocs = await historyCol
          .find(
            where
                .eq('userId', userId)
                .sortBy('playedAt', descending: true)
                .limit(40),
          )
          .toList();
      for (final doc in historyDocs) {
        final trackId = (doc['trackId'] as String?)?.trim() ?? '';
        final artistName = (doc['artistName'] as String?)?.trim() ?? '';
        final listenedSeconds = (doc['listenedSeconds'] as num?)?.toInt();
        final completedFlag = doc['completed'] as bool?;
        final skippedFlag = doc['skipped'] as bool?;

        if (trackId.isNotEmpty && !recentTrackIds.contains(trackId)) {
          recentTrackIds.add(trackId);
        }
        if (artistName.isNotEmpty &&
            !recentArtists.any(
              (a) => a.toLowerCase() == artistName.toLowerCase(),
            )) {
          recentArtists.add(artistName);
        }
        if (trackId.isNotEmpty) {
          final isSkipped =
              skippedFlag == true ||
              (listenedSeconds != null &&
                  listenedSeconds > 0 &&
                  listenedSeconds < 15 &&
                  completedFlag != true);
          final isCompleted =
              completedFlag == true ||
              (listenedSeconds != null && listenedSeconds >= 30);
          if (isSkipped && !skippedTrackIds.contains(trackId)) {
            skippedTrackIds.add(trackId);
          } else if (isCompleted && !completedTrackIds.contains(trackId)) {
            completedTrackIds.add(trackId);
          }
        }
      }
    }

    return UserListeningSignals(
      likedTrackIds: List<String>.unmodifiable(likedIds),
      followedArtistIds: List<String>.unmodifiable(followedArtistIds),
      followedArtistNames: List<String>.unmodifiable(followedArtistNames),
      recentTrackIds: List<String>.unmodifiable(recentTrackIds),
      recentArtistNames: List<String>.unmodifiable(recentArtists),
      completedTrackIds: List<String>.unmodifiable(completedTrackIds),
      skippedTrackIds: List<String>.unmodifiable(skippedTrackIds),
      playlistTrackIds: List<String>.unmodifiable(playlistTrackIds),
    );
  }

  @override
  Future<void> saveSnapshot({
    required String userId,
    required String category,
    required List<String> trackIds,
    required String strategy,
    required DateTime generatedAt,
  }) async {
    final collection = await _connection.getCollection(
      DatabaseCollections.recommendationSnapshots,
    );
    await collection.replaceOne(
      where.eq('userId', userId).eq('category', category),
      <String, dynamic>{
        'userId': userId,
        'category': category,
        'trackIds': trackIds,
        'strategy': strategy,
        'updatedAt': generatedAt.toUtc(),
      },
      upsert: true,
    );
  }
}
