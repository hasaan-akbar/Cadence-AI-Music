import '../models/track_model.dart';
import '../services/playback_service.dart';

/// Repository abstracting playback operations and track metadata retrieval.
class PlayerRepository {
  PlayerRepository({PlaybackService? playbackService})
    : _playbackService = playbackService ?? PlaybackService();

  final PlaybackService _playbackService;

  Future<void> startPlayback(TrackModel track) async {
    await _playbackService.session.configureAudioSession();
    await _playbackService.player.loadTrack(track);
    await _playbackService.player.play();
  }

  Future<void> pausePlayback() => _playbackService.player.pause();

  Future<void> seekTo(Duration position) =>
      _playbackService.player.seek(position);
}
