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
  static const String userSecurity = '/api/v1/users/me/security';
  static const String userChangePassword =
      '/api/v1/users/me/security/change-password';
  static String userSecuritySession(String sessionId) =>
      '/api/v1/users/me/security/sessions/$sessionId';
  static const String userRevokeOtherSessions =
      '/api/v1/users/me/security/sessions/revoke-others';
  static const String userSecurityExport = '/api/v1/users/me/security/export';
  static const String userDeleteAccount = '/api/v1/users/me/security/account';
  static const String userClearListeningHistory =
      '/api/v1/users/me/privacy/listening-history';
  static const String userClearSearchHistory =
      '/api/v1/users/me/privacy/search-history';

  // Backend Home & Discovery
  static const String homeFeed = '/api/v1/home/feed';
  static const String homeRecentlyPlayed = '/api/v1/home/recently-played';
  static String homeTrackLike(String trackId) =>
      '/api/v1/home/tracks/$trackId/like';
  static const String discoveryRecommendations =
      '/api/v1/discovery/recommendations';
  static const String discoveryRadar = '/api/v1/discovery/radar';
  static const String discoveryArchetypes = '/api/v1/discovery/archetypes';

  // Backend Search & Explore
  static const String search = '/api/v1/search';
  static const String searchExplore = '/api/v1/search/explore';
  static const String searchRecent = '/api/v1/search/recent';
  static String searchRecentItem(String searchId) =>
      '/api/v1/search/recent/$searchId';

  // Backend Personal Library (Strictly Authenticated)
  static const String library = '/api/v1/library';
  static const String libraryLiked = '/api/v1/library/liked';
  static String libraryLikedTrack(String trackId) =>
      '/api/v1/library/liked/$trackId';
  static const String libraryAlbums = '/api/v1/library/albums';
  static String libraryAlbum(String albumId) =>
      '/api/v1/library/albums/$albumId';
  static String libraryAlbumSave(String albumId) =>
      '/api/v1/library/albums/$albumId/save';
  static String libraryArtistFollow(String artistId) =>
      '/api/v1/library/artists/$artistId/follow';

  // Backend Playlists Hub & Playlist CRUD (Guest-Safe Curated + Owner-Scoped Personal)
  static const String playlists = '/api/v1/playlists';
  static const String playlistAiProposals = '/api/v1/playlists/ai-proposals';
  static String playlistItem(String playlistId) =>
      '/api/v1/playlists/$playlistId';
  static String playlistTracks(String playlistId) =>
      '/api/v1/playlists/$playlistId/tracks';
  static String playlistTrackItem(String playlistId, String trackId) =>
      '/api/v1/playlists/$playlistId/tracks/$trackId';

  // Backend Catalog Details (Guest-Safe Public Catalog + Optional Auth State)
  static String albumDetails(String albumId) => '/api/v1/albums/$albumId';
  static String artistProfile(String artistId) => '/api/v1/artists/$artistId';
  static String artistDiscography(String artistId) =>
      '/api/v1/artists/$artistId/discography';

  // Backend Media (MongoDB GridFS)
  static const String mediaUpload = '/api/v1/media/upload';
  static String mediaItem(String mediaId) => '/api/v1/media/$mediaId';
  static String mediaStream(String mediaId) => '/api/v1/media/$mediaId/stream';

  // Backend Offline Downloads Metadata & Sync (SRS FR-DL-01, FR-DL-02)
  static const String downloads = '/api/v1/downloads';
  static String downloadItem(String trackId) => '/api/v1/downloads/$trackId';

  // Backend Listening Insights Aggregation & Export (SRS Screen 22, FR-AN-01)
  static const String listeningInsights = '/api/v1/insights';
  static const String listeningInsightsExport = '/api/v1/insights/export';

  // Backend Notifications Inbox & Preferences (SRS Screen 26, FR-NOT-01)
  static const String notifications = '/api/v1/notifications';
  static const String notificationsReadAll = '/api/v1/notifications/read-all';
  static const String notificationsPreferences =
      '/api/v1/notifications/preferences';
  static String notificationItem(String notificationId) =>
      '/api/v1/notifications/$notificationId';
  static String notificationMarkRead(String notificationId) =>
      '/api/v1/notifications/$notificationId/read';

  // Backend Subscriptions & Entitlements (SRS FR-SUB-01, FR-SUB-02, Screen 33)
  static const String subscriptionPlans = '/api/v1/subscriptions/plans';
  static const String subscriptionMe = '/api/v1/subscriptions/me';
  static const String subscriptionEntitlementCheck =
      '/api/v1/subscriptions/entitlements/check';
  static const String subscriptionTrial = '/api/v1/subscriptions/trial';
  static const String subscriptionCancel = '/api/v1/subscriptions/cancel';
  static const String subscriptionCheckout = '/api/v1/subscriptions/checkout';
  static const String subscriptionTransactions =
      '/api/v1/subscriptions/transactions';

  // Backend Sponsored Audio Eligibility & Consent (SRS Screen 44, §2.2, OD-08)
  static const String sponsoredAudioStatus = '/api/v1/sponsored-audio/status';
  static const String sponsoredAudioConsent = '/api/v1/sponsored-audio/consent';
  static String sponsoredAudioSaveOffer(String campaignId) =>
      '/api/v1/sponsored-audio/offers/$campaignId/save';
  static String sponsoredAudioRemoveOffer(String campaignId) =>
      '/api/v1/sponsored-audio/offers/$campaignId';

  // Backend Social Sonic Sync Private Sessions (SRS Screen 41, §2.3, §12.4)
  static const String socialSyncOverview = '/api/v1/social-sync/overview';
  static const String socialSyncSessions = '/api/v1/social-sync/sessions';
  static const String socialSyncJoin = '/api/v1/social-sync/sessions/join';
  static String socialSyncSession(String sessionId) =>
      '/api/v1/social-sync/sessions/$sessionId';
  static String socialSyncPlayback(String sessionId) =>
      '/api/v1/social-sync/sessions/$sessionId/playback';
  static String socialSyncLeave(String sessionId) =>
      '/api/v1/social-sync/sessions/$sessionId/leave';

  // Backend Lyrics & Personal Lyric Versions
  static const String userLyrics = '/api/v1/lyrics';
  static String userLyricsItem(String lyricsId) => '/api/v1/lyrics/$lyricsId';
  static String userLyricsFavorite(String lyricsId) =>
      '/api/v1/lyrics/$lyricsId/favorite';
  static const String transliterateLyrics = '/api/v1/lyrics/transliterate';
  static const String generateLyrics = '/api/v1/lyrics/generate';
  static const String translateLyrics = '/api/v1/lyrics/translate';
  static const String identifyLyrics = '/api/v1/lyrics/identify';
  static String trackLyrics(String trackId) => '/api/v1/lyrics/tracks/$trackId';
  static String trackLyricsVariants(String trackId) =>
      '/api/v1/lyrics/tracks/$trackId/variants';
  static String trackLyricsVersions(String trackId) =>
      '/api/v1/lyrics/tracks/$trackId/versions';
  static String trackLyricsVersionItem(String trackId, String lyricsId) =>
      '/api/v1/lyrics/tracks/$trackId/versions/$lyricsId';

  // Backend AI Assistant (Strictly Authenticated, Server-Side AI Provider)
  static const String assistantMessages = '/api/v1/assistant/messages';
  static String assistantMessageItem(String messageId) =>
      '/api/v1/assistant/messages/$messageId';
  static const String assistantConversations =
      '/api/v1/assistant/conversations';
  static String assistantConversationItem(String conversationId) =>
      '/api/v1/assistant/conversations/$conversationId';
  static const String assistantRecommendations =
      '/api/v1/assistant/recommendations';
  static const String assistantRecommendationsFeed =
      '/api/v1/assistant/recommendations/feed';
  static const String assistantMoodActivityDiscovery =
      '/api/v1/assistant/recommendations/mood-activity';
  static String assistantSimilarTracks(String trackId) =>
      '/api/v1/assistant/recommendations/similar/$trackId';
  static const String assistantPersonalizationEvents =
      '/api/v1/assistant/personalization/events';
  static const String assistantPersonalizationProfile =
      '/api/v1/assistant/personalization/profile';
  static const String assistantPersonalizationInsights =
      '/api/v1/assistant/personalization/insights';
  static const String assistantPersonalizationHistory =
      '/api/v1/assistant/personalization/history';

  // Backend AI Radio Stations (Guest-Safe Public + Owner-Scoped Custom Stations)
  static const String radioStations = '/api/v1/radio/stations';
  static String radioStationItem(String stationId) =>
      '/api/v1/radio/stations/$stationId';

  // Backend AI Studio (Capabilities, Taste Profile, Real Audio Synthesis & Stems)
  static const String studioOverview = '/api/v1/studio/overview';
  static const String studioTasks = '/api/v1/studio/tasks';
  static String studioTaskItem(String taskId) => '/api/v1/studio/tasks/$taskId';
  static String studioTaskCancel(String taskId) =>
      '/api/v1/studio/tasks/$taskId/cancel';

  // Backend Online Music (Jamendo API v3.0 via Dart Backend)
  static const String onlineMusicSearch = '/api/v1/music/online/search';
  static const String onlineMusicTrending = '/api/v1/music/online/trending';
  static String onlineMusicTrack(String id) => '/api/v1/music/online/track/$id';
  static const String onlineMusicGenres = '/api/v1/music/online/genres';
  static const String onlineMusicArtists = '/api/v1/music/online/artists';
  static String onlineMusicArtist(String id) =>
      '/api/v1/music/online/artists/$id';
  static String onlineMusicArtistTracks(String id) =>
      '/api/v1/music/online/artists/$id/tracks';
  static const String onlineMusicAlbums = '/api/v1/music/online/albums';
  static String onlineMusicAlbum(String id) =>
      '/api/v1/music/online/albums/$id';
  static String onlineMusicAlbumTracks(String id) =>
      '/api/v1/music/online/albums/$id/tracks';

  // Backend Online Music (Audius REST API v1 via Dart Backend)
  static const String onlineMusicAudiusSearch =
      '/api/v1/music/online/audius/search';
  static const String onlineMusicAudiusTrending =
      '/api/v1/music/online/audius/trending';
  static String onlineMusicAudiusTrack(String id) =>
      '/api/v1/music/online/audius/tracks/$id';
  static String onlineMusicAudiusTrackStream(String id) =>
      '/api/v1/music/online/audius/tracks/$id/stream';
  static const String onlineMusicAudiusArtistsSearch =
      '/api/v1/music/online/audius/artists/search';
  static String onlineMusicAudiusArtist(String id) =>
      '/api/v1/music/online/audius/artists/$id';
  static String onlineMusicAudiusArtistTracks(String id) =>
      '/api/v1/music/online/audius/artists/$id/tracks';
  static const String onlineMusicAudiusPlaylistsSearch =
      '/api/v1/music/online/audius/playlists/search';
  static String onlineMusicAudiusPlaylist(String id) =>
      '/api/v1/music/online/audius/playlists/$id';
  static String onlineMusicAudiusPlaylistTracks(String id) =>
      '/api/v1/music/online/audius/playlists/$id/tracks';

  // AI Services
  static const String assistantChat = '/api/v1/assistant/messages';
  static const String generatePlaylist = '/api/v1/playlists/ai-proposals';
  static const String radioStream = '/api/v1/radio/stations';
  static const String studioSynthesize = '/api/v1/studio/synthesize';
  static const String stemIsolation = '/api/v1/studio/stems';
}
