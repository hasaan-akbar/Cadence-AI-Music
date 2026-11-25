import 'audio_player_service.dart';
import 'audio_session_service.dart';

/// Coordinates audio session lifecycle with player transport operations.
class PlaybackService {
  PlaybackService({
    AudioPlayerService? audioPlayerService,
    AudioSessionService? audioSessionService,
  }) : _audioPlayerService = audioPlayerService ?? const AudioPlayerService(),
       _audioSessionService =
           audioSessionService ?? const AudioSessionService();

  final AudioPlayerService _audioPlayerService;
  final AudioSessionService _audioSessionService;

  AudioPlayerService get player => _audioPlayerService;
  AudioSessionService get session => _audioSessionService;
}
