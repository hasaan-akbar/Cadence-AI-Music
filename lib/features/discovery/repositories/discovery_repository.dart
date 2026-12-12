import '../models/discovery_radar_model.dart';
import '../models/recommendation_model.dart';
import '../models/sound_archetype_model.dart';
import '../services/discovery_service.dart';

/// Repository coordinating personalized music discovery recommendations,
/// Sonic Discovery Radar queries, user taste preferences, and explicit
/// user playback/like persistence.
class DiscoveryRepository {
  DiscoveryRepository({DiscoveryService? service})
    : _service = service ?? DiscoveryService();

  final DiscoveryService _service;

  Future<DiscoveryRecommendationsPayload> getDiscoveryPayload({
    String? category,
    String? mood,
    String? accessToken,
    int limit = 20,
  }) async {
    final raw = await _service.fetchRecommendations(
      category: category,
      mood: mood,
      accessToken: accessToken,
      limit: limit,
    );
    return DiscoveryRecommendationsPayload.fromResponse(raw);
  }

  Future<DiscoveryRadarPayload> getDiscoveryRadar({
    String mode = 'radar_feed',
    String? cluster,
    int? minBpm,
    int? maxBpm,
    String? accessToken,
    int limit = 16,
  }) async {
    final raw = await _service.fetchRadar(
      mode: mode,
      cluster: cluster,
      minBpm: minBpm,
      maxBpm: maxBpm,
      accessToken: accessToken,
      limit: limit,
    );
    return DiscoveryRadarPayload.fromResponse(raw);
  }

  Future<SoundArchetypesPayload> getSoundArchetypes({
    String? tag,
    String? accessToken,
    int limit = 12,
  }) async {
    final raw = await _service.fetchArchetypes(
      tag: tag,
      accessToken: accessToken,
      limit: limit,
    );
    return SoundArchetypesPayload.fromResponse(raw);
  }

  Future<List<String>> updateFavoriteGenres({
    required List<String> favoriteGenres,
    required String accessToken,
  }) async {
    final raw = await _service.updateFavoriteGenres(
      favoriteGenres: favoriteGenres,
      accessToken: accessToken,
    );
    final data = raw['data'] is Map<String, dynamic>
        ? raw['data'] as Map<String, dynamic>
        : raw;
    final genres = data['favoriteGenres'];
    if (genres is List) {
      return genres.whereType<String>().toList(growable: false);
    }
    return favoriteGenres;
  }

  Future<List<RecommendationModel>> getRecommendations({
    String? category,
    String? mood,
    String? accessToken,
  }) async {
    final payload = await getDiscoveryPayload(
      category: category,
      mood: mood,
      accessToken: accessToken,
    );
    return payload.recommendations;
  }

  Future<void> recordPlay({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 30,
  }) {
    return _service.recordPlay(
      trackId: trackId,
      accessToken: accessToken,
      listenedSeconds: listenedSeconds,
    );
  }

  Future<void> recordRadarPlay({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 30,
  }) {
    return _service.recordRadarPlay(
      trackId: trackId,
      accessToken: accessToken,
      listenedSeconds: listenedSeconds,
    );
  }

  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) {
    return _service.toggleTrackLike(trackId: trackId, accessToken: accessToken);
  }
}
