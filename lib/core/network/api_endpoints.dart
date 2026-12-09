/// Endpoint paths for the Cadence AI Dart backend REST API and AI services.
abstract final class ApiEndpoints {
  // Backend Health
  static const String health = '/health';
  static const String backendHealth = '/api/v1/health';

  // Backend Authentication (Dart Shelf + MongoDB)
  static const String authSession = '/api/v1/auth/session';
  static const String authRegister = '/api/v1/auth/register';
  static const String authLogin = '/api/v1/auth/login';
  static const String authLogout = '/api/v1/auth/logout';
  static const String authRefresh = '/api/v1/auth/refresh';
  static const String authVerifyEmail = '/api/v1/auth/verify-email';
  static const String authForgotPassword = '/api/v1/auth/forgot-password';
  static const String authResetPassword = '/api/v1/auth/reset-password';

  // Backend Users
  static const String currentUser = '/api/v1/users/me';
  static const String userPreferences = '/api/v1/users/me/preferences';

  // Backend Home & Discovery
  static const String homeFeed = '/api/v1/home/feed';
  static const String homeRecentlyPlayed = '/api/v1/home/recently-played';
  static String homeTrackLike(String trackId) =>
      '/api/v1/home/tracks/$trackId/like';
  static const String discoveryRecommendations =
      '/api/v1/discovery/recommendations';

  // Backend Search & Explore
  static const String search = '/api/v1/search';
  static const String searchExplore = '/api/v1/search/explore';
  static const String searchRecent = '/api/v1/search/recent';
  static String searchRecentItem(String searchId) =>
      '/api/v1/search/recent/$searchId';

  // Backend Media (MongoDB GridFS)
  static const String mediaUpload = '/api/v1/media/upload';
  static String mediaItem(String mediaId) => '/api/v1/media/$mediaId';
  static String mediaStream(String mediaId) => '/api/v1/media/$mediaId/stream';

  // AI Services
  static const String assistantChat = '/ai/assistant/chat';
  static const String generatePlaylist = '/ai/playlist/generate';
  static const String radioStream = '/ai/radio/stations';
  static const String studioSynthesize = '/ai/studio/synthesize';
  static const String stemIsolation = '/ai/studio/stems';
  static const String lyricsSync = '/ai/lyrics/sync';
}
