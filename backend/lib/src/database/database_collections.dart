/// Centralized MongoDB collection names for the Cadence AI backend.
abstract final class DatabaseCollections {
  // Authentication & Session Management
  static const String users = 'users';
  static const String sessions = 'sessions';
  static const String refreshTokens = 'refresh_tokens';
  static const String emailVerifications = 'email_verifications';
  static const String passwordResets = 'password_resets';

  // Music Catalog & User Data
  static const String tracks = 'tracks';
  static const String albums = 'albums';
  static const String artists = 'artists';
  static const String playlists = 'playlists';
  static const String likedTracks = 'liked_tracks';
  static const String savedAlbums = 'saved_albums';
  static const String followedArtists = 'followed_artists';
  static const String listeningHistory = 'listening_history';
  static const String recentSearches = 'recent_searches';
  static const String lyrics = 'lyrics';
  static const String userLyrics = 'user_lyrics';
  static const String assistantMessages = 'assistant_messages';
  static const String assistantConversations = 'assistant_conversations';
  static const String recommendationSnapshots = 'recommendation_snapshots';
  static const String personalizationEvents = 'personalization_events';
  static const String aiTasks = 'ai_tasks';
  static const String radioStations = 'radio_stations';
  static const String notifications = 'notifications';
  static const String subscriptions = 'subscriptions';
  static const String paymentTransactions = 'payment_transactions';
  static const String syncSessions = 'sync_sessions';
  static const String listeningInsights = 'listening_insights';
  static const String mediaMetadata = 'media_metadata';
  static const String downloads = 'downloads';
}
