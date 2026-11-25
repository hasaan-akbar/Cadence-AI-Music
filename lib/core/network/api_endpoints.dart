/// Endpoint paths for the Python AI processing and recommendation service.
abstract final class ApiEndpoints {
  static const String health = '/health';
  static const String assistantChat = '/ai/assistant/chat';
  static const String generatePlaylist = '/ai/playlist/generate';
  static const String radioStream = '/ai/radio/stations';
  static const String studioSynthesize = '/ai/studio/synthesize';
  static const String stemIsolation = '/ai/studio/stems';
  static const String discoveryRecommendations =
      '/ai/discovery/recommendations';
  static const String lyricsSync = '/ai/lyrics/sync';
}
