/// Firebase project identifiers, Firestore collection names, and Storage paths.
abstract final class FirebaseConstants {
  static const String projectId = 'cadence-ai-music';

  // Firestore Collections
  static const String usersCollection = 'users';
  static const String tracksCollection = 'tracks';
  static const String albumsCollection = 'albums';
  static const String artistsCollection = 'artists';
  static const String playlistsCollection = 'playlists';
  static const String lyricsCollection = 'lyrics';
  static const String radioStationsCollection = 'radio_stations';
  static const String notificationsCollection = 'notifications';
  static const String subscriptionsCollection = 'subscriptions';
  static const String insightsCollection = 'listening_insights';

  // Firebase Storage Paths
  static const String audioStoragePath = 'audio/tracks';
  static const String artworkStoragePath = 'images/artwork';
  static const String avatarsStoragePath = 'images/avatars';
  static const String stemsStoragePath = 'audio/stems';
}
