import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../models/track_model.dart';
import '../services/playback_service.dart';

/// Repository abstracting real audio playback commands, live engine streams,
/// and authenticated backend playback persistence (`POST /api/v1/home/recently-played`).
class PlayerRepository {
  PlayerRepository({PlaybackService? playbackService, ApiClient? apiClient})
    : _playbackService = playbackService ?? PlaybackService(),
      _apiClient = apiClient ?? ApiClient();

  final PlaybackService _playbackService;
  final ApiClient _apiClient;

  PlaybackService get playbackService => _playbackService;

  Stream<Duration> get positionStream => _playbackService.positionStream;
  Stream<Duration> get bufferedPositionStream =>
      _playbackService.bufferedPositionStream;
  Stream<Duration> get durationStream => _playbackService.durationStream;
  Stream<PlaybackStatus> get statusStream => _playbackService.statusStream;
  Stream<void> get completedStream => _playbackService.completedStream;

  Future<Duration?> startPlayback(
    TrackModel track, {
    String? accessToken,
    double volume = 1.0,
    PlayerRepeatMode repeatMode = PlayerRepeatMode.off,
  }) async {
    final headers = (accessToken != null && accessToken.isNotEmpty)
        ? ApiClient.bearerHeaders(accessToken)
        : null;
    return _playbackService.loadAndPlay(
      track,
      headers: headers,
      volume: volume,
      repeatMode: repeatMode,
    );
  }

  Future<void> resumePlayback() => _playbackService.resume();

  Future<void> pausePlayback() => _playbackService.pause();

  Future<void> seekTo(Duration position) => _playbackService.seek(position);

  Future<void> setVolume(double volume) => _playbackService.setVolume(volume);

  Future<void> setRepeatMode(PlayerRepeatMode mode) =>
      _playbackService.setLoopMode(mode);

  Future<void> stopPlayback() => _playbackService.stop();

  /// Persists listening history when authenticated (SRS FR-LIB-03).
  Future<void> recordPlayEvent({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 0,
    String source = 'full_player',
  }) async {
    await _apiClient.post(
      ApiEndpoints.homeRecentlyPlayed,
      body: <String, dynamic>{
        'trackId': trackId,
        'listenedSeconds': listenedSeconds,
        'source': source,
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }

  /// Toggles liked state for the active track (`POST /api/v1/home/tracks/<id>/like`).
  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.homeTrackLike(trackId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is Map<String, dynamic>) {
      return data['isLiked'] as bool? ?? false;
    }
    return response['isLiked'] as bool? ?? false;
  }

  Future<void> dispose() => _playbackService.dispose();
}
