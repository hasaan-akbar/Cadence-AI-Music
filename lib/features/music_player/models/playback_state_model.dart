import '../../../shared/enums/playback_status.dart';
import 'track_model.dart';

/// Snapshot of the player's current playback state.
class PlaybackStateModel {
  const PlaybackStateModel({
    this.currentTrack,
    this.status = PlaybackStatus.idle,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 1.0,
    this.isShuffleEnabled = false,
    this.isRepeatEnabled = false,
  });

  final TrackModel? currentTrack;
  final PlaybackStatus status;
  final Duration position;
  final Duration duration;
  final double volume;
  final bool isShuffleEnabled;
  final bool isRepeatEnabled;

  PlaybackStateModel copyWith({
    TrackModel? currentTrack,
    PlaybackStatus? status,
    Duration? position,
    Duration? duration,
    double? volume,
    bool? isShuffleEnabled,
    bool? isRepeatEnabled,
  }) {
    return PlaybackStateModel(
      currentTrack: currentTrack ?? this.currentTrack,
      status: status ?? this.status,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      volume: volume ?? this.volume,
      isShuffleEnabled: isShuffleEnabled ?? this.isShuffleEnabled,
      isRepeatEnabled: isRepeatEnabled ?? this.isRepeatEnabled,
    );
  }
}
