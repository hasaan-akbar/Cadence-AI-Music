import '../../../core/constants/api_constants.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../models/track_model.dart';
import '../services/audio_player_service.dart';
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
    String? audioQuality,
    double volume = 1.0,
    PlayerRepeatMode repeatMode = PlayerRepeatMode.off,
  }) async {
    // Only attach Cadence Bearer JWT and quality headers when streaming from
    // our own backend. Never leak credentials to external CDNs such as Jamendo.
    final shouldAttachBackendHeaders = _isCadenceBackendAudioUrl(track);
    final headers = shouldAttachBackendHeaders
        ? <String, String>{
            if (accessToken != null && accessToken.isNotEmpty)
              ...ApiClient.bearerHeaders(accessToken),
            if (audioQuality != null && audioQuality.trim().isNotEmpty)
              'X-Cadence-Audio-Quality': audioQuality.trim(),
          }
        : const <String, String>{};
    return _playbackService.loadAndPlay(
      track,
      headers: headers.isEmpty ? null : headers,
      volume: volume,
      repeatMode: repeatMode,
    );
  }

  static bool _isCadenceBackendAudioUrl(TrackModel track) {
    if (track.isLocal || track.isJamendo) return false;
    final raw = track.audioUrl.trim();
    if (raw.isEmpty) return false;
    if (raw.startsWith('/api/') || raw.startsWith('/ai/')) return true;
    final base = ApiConstants.baseUrl.trim();
    return base.isNotEmpty && raw.startsWith(base);
  }

  Future<void> resumePlayback() => _playbackService.resume();

  Future<void> pausePlayback() => _playbackService.pause();

  Future<void> seekTo(Duration position) => _playbackService.seek(position);

  Future<void> setVolume(double volume) => _playbackService.setVolume(volume);

  Future<void> setRepeatMode(PlayerRepeatMode mode) =>
      _playbackService.setLoopMode(mode);

  EqualizerCapabilities get equalizerCapabilities =>
      _playbackService.equalizerCapabilities;

  Future<void> applyEqualizer({
    required bool enabled,
    required List<double> bandGainsDb,
    double preampDb = 0.0,
  }) {
    return _playbackService.applyEqualizer(
      enabled: enabled,
      bandGainsDb: bandGainsDb,
      preampDb: preampDb,
    );
  }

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
