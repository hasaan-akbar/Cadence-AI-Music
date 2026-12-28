import 'database_collections.dart';
import 'mongo_connection.dart';

/// Declarative definition for a MongoDB collection index.
class IndexDefinition {
  const IndexDefinition({
    required this.collection,
    required this.name,
    required this.keys,
    this.unique = false,
    this.sparse = false,
  });

  final String collection;
  final String name;
  final Map<String, Object> keys;
  final bool unique;
  final bool sparse;
}

/// Central registry and idempotent initializer for Cadence AI MongoDB indexes,
/// including required GridFS bucket indexes (not auto-created by `mongo_dart`).
class DatabaseIndexes {
  const DatabaseIndexes({
    required this.connection,
    this.gridFsBucketName = 'cadence_media',
  });

  final MongoConnection connection;
  final String gridFsBucketName;

  List<IndexDefinition> get definitions => <IndexDefinition>[
    const IndexDefinition(
      collection: DatabaseCollections.users,
      name: 'idx_users_user_id_unique',
      keys: <String, Object>{'userId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.users,
      name: 'idx_users_email_unique',
      keys: <String, Object>{'email': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.sessions,
      name: 'idx_sessions_session_id_unique',
      keys: <String, Object>{'sessionId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.sessions,
      name: 'idx_sessions_user_id',
      keys: <String, Object>{'userId': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.sessions,
      name: 'idx_sessions_expires_at',
      keys: <String, Object>{'expiresAt': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.refreshTokens,
      name: 'idx_refresh_tokens_hash_unique',
      keys: <String, Object>{'tokenHash': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.refreshTokens,
      name: 'idx_refresh_tokens_session_id',
      keys: <String, Object>{'sessionId': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.refreshTokens,
      name: 'idx_refresh_tokens_user_revoked',
      keys: <String, Object>{'userId': 1, 'revoked': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.passwordResets,
      name: 'idx_password_resets_token_hash_unique',
      keys: <String, Object>{'tokenHash': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.passwordResets,
      name: 'idx_password_resets_reset_id',
      keys: <String, Object>{'resetId': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.passwordResets,
      name: 'idx_password_resets_user_used',
      keys: <String, Object>{'userId': 1, 'used': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.emailVerifications,
      name: 'idx_email_verifications_token_hash_unique',
      keys: <String, Object>{'tokenHash': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.emailVerifications,
      name: 'idx_email_verifications_id',
      keys: <String, Object>{'verificationId': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.playlists,
      name: 'idx_playlists_owner_id',
      keys: <String, Object>{'ownerId': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.playlists,
      name: 'idx_playlists_owner_updated',
      keys: <String, Object>{'ownerId': 1, 'updatedAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.playlists,
      name: 'idx_playlists_visibility_updated',
      keys: <String, Object>{'visibility': 1, 'updatedAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.tracks,
      name: 'idx_tracks_track_id_unique',
      keys: <String, Object>{'trackId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.tracks,
      name: 'idx_tracks_trending_score',
      keys: <String, Object>{'trendingScore': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.tracks,
      name: 'idx_tracks_categories',
      keys: <String, Object>{'categories': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.likedTracks,
      name: 'idx_liked_tracks_user_track_unique',
      keys: <String, Object>{'userId': 1, 'trackId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.likedTracks,
      name: 'idx_liked_tracks_user_created',
      keys: <String, Object>{'userId': 1, 'createdAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.savedAlbums,
      name: 'idx_saved_albums_user_album_unique',
      keys: <String, Object>{'userId': 1, 'albumId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.savedAlbums,
      name: 'idx_saved_albums_user_created',
      keys: <String, Object>{'userId': 1, 'createdAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.followedArtists,
      name: 'idx_followed_artists_user_artist_unique',
      keys: <String, Object>{'userId': 1, 'artistId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.followedArtists,
      name: 'idx_followed_artists_user_created',
      keys: <String, Object>{'userId': 1, 'createdAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.listeningHistory,
      name: 'idx_listening_history_user_played_at',
      keys: <String, Object>{'userId': 1, 'playedAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.tracks,
      name: 'idx_tracks_title',
      keys: <String, Object>{'title': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.tracks,
      name: 'idx_tracks_artist_name',
      keys: <String, Object>{'artistName': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.tracks,
      name: 'idx_tracks_genres',
      keys: <String, Object>{'genres': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.tracks,
      name: 'idx_tracks_ai_synthesized',
      keys: <String, Object>{'isAiSynthesized': 1, 'trendingScore': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.tracks,
      name: 'idx_tracks_bpm',
      keys: <String, Object>{'bpm': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.tracks,
      name: 'idx_tracks_album_id',
      keys: <String, Object>{'albumId': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.tracks,
      name: 'idx_tracks_artist_id_plays',
      keys: <String, Object>{'artistId': 1, 'playCount': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.artists,
      name: 'idx_artists_artist_id_unique',
      keys: <String, Object>{'artistId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.artists,
      name: 'idx_artists_name',
      keys: <String, Object>{'name': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.albums,
      name: 'idx_albums_album_id_unique',
      keys: <String, Object>{'albumId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.albums,
      name: 'idx_albums_title',
      keys: <String, Object>{'title': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.albums,
      name: 'idx_albums_artist_id_year',
      keys: <String, Object>{'artistId': 1, 'releaseYear': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.playlists,
      name: 'idx_playlists_name',
      keys: <String, Object>{'name': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.recentSearches,
      name: 'idx_recent_searches_user_created',
      keys: <String, Object>{'userId': 1, 'createdAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.recentSearches,
      name: 'idx_recent_searches_user_query_unique',
      keys: <String, Object>{'userId': 1, 'normalizedQuery': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.mediaMetadata,
      name: 'idx_media_metadata_media_id_unique',
      keys: <String, Object>{'mediaId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.mediaMetadata,
      name: 'idx_media_metadata_gridfs_file_id_unique',
      keys: <String, Object>{'gridFsFileId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.lyrics,
      name: 'idx_lyrics_lyrics_id_unique',
      keys: <String, Object>{'lyricsId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.lyrics,
      name: 'idx_lyrics_track_owner_updated',
      keys: <String, Object>{'trackId': 1, 'ownerId': 1, 'updatedAt': -1},
    ),
    // Stage 10.4: Persistent AI lyrics & language-variant indexes.
    const IndexDefinition(
      collection: DatabaseCollections.lyrics,
      name: 'idx_lyrics_variant_key_unique',
      keys: <String, Object>{'variantKey': 1},
      unique: true,
      sparse: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.lyrics,
      name: 'idx_lyrics_track_display_lang_source',
      keys: <String, Object>{
        'trackId': 1,
        'displayLanguage': 1,
        'lyricsType': 1,
        'lyricsSource': 1,
      },
    ),
    const IndexDefinition(
      collection: DatabaseCollections.lyrics,
      name: 'idx_lyrics_fingerprint_display_lang',
      keys: <String, Object>{
        'trackFingerprint': 1,
        'displayLanguage': 1,
        'updatedAt': -1,
      },
      sparse: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.userLyrics,
      name: 'idx_user_lyrics_id_unique',
      keys: <String, Object>{'lyricsId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.userLyrics,
      name: 'idx_user_lyrics_user_id',
      keys: <String, Object>{'userId': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.userLyrics,
      name: 'idx_user_lyrics_user_updated',
      keys: <String, Object>{'userId': 1, 'updatedAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.userLyrics,
      name: 'idx_user_lyrics_user_created',
      keys: <String, Object>{'userId': 1, 'createdAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.userLyrics,
      name: 'idx_user_lyrics_user_title',
      keys: <String, Object>{'userId': 1, 'title': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.assistantMessages,
      name: 'idx_assistant_messages_message_id_unique',
      keys: <String, Object>{'messageId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.assistantMessages,
      name: 'idx_assistant_messages_user_created',
      keys: <String, Object>{'userId': 1, 'createdAt': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.assistantMessages,
      name: 'idx_assistant_messages_user_idempotency',
      keys: <String, Object>{'userId': 1, 'idempotencyKey': 1},
      sparse: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.assistantMessages,
      name: 'idx_assistant_messages_user_conversation_created',
      keys: <String, Object>{'userId': 1, 'conversationId': 1, 'createdAt': 1},
      sparse: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.assistantConversations,
      name: 'idx_assistant_conversations_id_unique',
      keys: <String, Object>{'conversationId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.assistantConversations,
      name: 'idx_assistant_conversations_user_updated',
      keys: <String, Object>{'userId': 1, 'updatedAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.recommendationSnapshots,
      name: 'idx_recommendation_snapshots_user_category_unique',
      keys: <String, Object>{'userId': 1, 'category': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.personalizationEvents,
      name: 'idx_personalization_events_id_unique',
      keys: <String, Object>{'eventId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.personalizationEvents,
      name: 'idx_personalization_events_user_occurred',
      keys: <String, Object>{'userId': 1, 'occurredAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.personalizationEvents,
      name: 'idx_personalization_events_user_type_occurred',
      keys: <String, Object>{'userId': 1, 'eventType': 1, 'occurredAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.radioStations,
      name: 'idx_radio_stations_station_id_unique',
      keys: <String, Object>{'stationId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.radioStations,
      name: 'idx_radio_stations_visibility_category',
      keys: <String, Object>{'visibility': 1, 'category': 1, 'updatedAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.radioStations,
      name: 'idx_radio_stations_owner_updated',
      keys: <String, Object>{'ownerId': 1, 'updatedAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.aiTasks,
      name: 'idx_ai_tasks_task_id_unique',
      keys: <String, Object>{'taskId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.aiTasks,
      name: 'idx_ai_tasks_user_updated',
      keys: <String, Object>{'userId': 1, 'updatedAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.aiTasks,
      name: 'idx_ai_tasks_user_idempotency',
      keys: <String, Object>{'userId': 1, 'idempotencyKey': 1},
      sparse: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.downloads,
      name: 'idx_downloads_user_track_unique',
      keys: <String, Object>{'userId': 1, 'trackId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.downloads,
      name: 'idx_downloads_user_updated',
      keys: <String, Object>{'userId': 1, 'updatedAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.listeningInsights,
      name: 'idx_listening_insights_user_period_unique',
      keys: <String, Object>{'userId': 1, 'period': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.notifications,
      name: 'idx_notifications_notification_id_unique',
      keys: <String, Object>{'notificationId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.notifications,
      name: 'idx_notifications_user_created',
      keys: <String, Object>{'userId': 1, 'createdAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.notifications,
      name: 'idx_notifications_user_read_created',
      keys: <String, Object>{'userId': 1, 'readAt': 1, 'createdAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.subscriptions,
      name: 'idx_subscriptions_user_id_unique',
      keys: <String, Object>{'userId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.subscriptions,
      name: 'idx_subscriptions_status_effective_until',
      keys: <String, Object>{'status': 1, 'effectiveUntil': 1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.paymentTransactions,
      name: 'idx_payment_transactions_tx_id_unique',
      keys: <String, Object>{'transactionId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.paymentTransactions,
      name: 'idx_payment_transactions_user_created',
      keys: <String, Object>{'userId': 1, 'createdAt': -1},
    ),
    const IndexDefinition(
      collection: DatabaseCollections.paymentTransactions,
      name: 'idx_payment_transactions_idempotency',
      keys: <String, Object>{'userId': 1, 'idempotencyKey': 1},
      unique: true,
      sparse: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.syncSessions,
      name: 'idx_sync_sessions_session_id_unique',
      keys: <String, Object>{'sessionId': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.syncSessions,
      name: 'idx_sync_sessions_invite_code_unique',
      keys: <String, Object>{'inviteCode': 1},
      unique: true,
    ),
    const IndexDefinition(
      collection: DatabaseCollections.syncSessions,
      name: 'idx_sync_sessions_member_updated',
      keys: <String, Object>{'memberIds': 1, 'updatedAt': -1},
    ),
    // GridFS specification indexes (mongo_dart does not ensure these automatically).
    IndexDefinition(
      collection: '$gridFsBucketName.files',
      name: 'idx_gridfs_files_filename_upload_date',
      keys: const <String, Object>{'filename': 1, 'uploadDate': 1},
    ),
    IndexDefinition(
      collection: '$gridFsBucketName.chunks',
      name: 'idx_gridfs_chunks_files_id_n_unique',
      keys: const <String, Object>{'files_id': 1, 'n': 1},
      unique: true,
    ),
  ];

  /// Creates all declared indexes idempotently against the active MongoDB database.
  Future<void> ensureIndexes() async {
    final db = connection.db;
    for (final index in definitions) {
      await db.createIndex(
        index.collection,
        keys: Map<String, dynamic>.from(index.keys),
        unique: index.unique,
        sparse: index.sparse,
        name: index.name,
      );
    }
  }
}
