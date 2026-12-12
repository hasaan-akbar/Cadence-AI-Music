import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import 'track_model.dart';

/// Immutable snapshot of the player's current playback state (SRS FR-PLAY-01..08).
class PlaybackStateModel {
  const PlaybackStateModel({
    this.currentTrack,
    this.status = PlaybackStatus.idle,
    this.position = Duration.zero,
    this.bufferedPosition = Duration.zero,
    this.duration = Duration.zero,
    this.volume = 1.0,
    this.isMuted = false,
    this.isShuffleEnabled = false,
    this.repeatMode = PlayerRepeatMode.off,
    bool? isRepeatEnabled,
    this.contextLabel,
    this.errorMessage,
  }) : _legacyRepeatEnabled = isRepeatEnabled;

  final TrackModel? currentTrack;
  final PlaybackStatus status;
  final Duration position;
  final Duration bufferedPosition;
  final Duration duration;
  final double volume;
  final bool isMuted;
  final bool isShuffleEnabled;
  final PlayerRepeatMode repeatMode;
  final bool? _legacyRepeatEnabled;
  final String? contextLabel;
  final String? errorMessage;

  bool get isRepeatEnabled =>
      _legacyRepeatEnabled ?? (repeatMode != PlayerRepeatMode.off);

  bool get isPlaying => status == PlaybackStatus.playing;

  bool get isLoadingOrBuffering =>
      status == PlaybackStatus.loading || status == PlaybackStatus.buffering;

  double get effectiveVolume => isMuted ? 0.0 : volume.clamp(0.0, 1.0);

  /// Normalized playback progress in `[0.0, 1.0]`.
  double get progress {
    if (duration.inMilliseconds <= 0) return 0.0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  /// Remaining duration for the active track, never negative.
  Duration get remaining {
    final diff = duration - position;
    return diff.isNegative ? Duration.zero : diff;
  }

  PlaybackStateModel copyWith({
    TrackModel? currentTrack,
    bool clearTrack = false,
    PlaybackStatus? status,
    Duration? position,
    Duration? bufferedPosition,
    Duration? duration,
    double? volume,
    bool? isMuted,
    bool? isShuffleEnabled,
    PlayerRepeatMode? repeatMode,
    bool? isRepeatEnabled,
    String? contextLabel,
    bool clearContextLabel = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    final resolvedPlayerRepeatMode =
        repeatMode ??
        (isRepeatEnabled != null
            ? (isRepeatEnabled ? PlayerRepeatMode.all : PlayerRepeatMode.off)
            : this.repeatMode);

    return PlaybackStateModel(
      currentTrack: clearTrack ? null : (currentTrack ?? this.currentTrack),
      status: status ?? this.status,
      position: position ?? this.position,
      bufferedPosition: bufferedPosition ?? this.bufferedPosition,
      duration: duration ?? this.duration,
      volume: volume ?? this.volume,
      isMuted: isMuted ?? this.isMuted,
      isShuffleEnabled: isShuffleEnabled ?? this.isShuffleEnabled,
      repeatMode: resolvedPlayerRepeatMode,
      contextLabel: clearContextLabel
          ? null
          : (contextLabel ?? this.contextLabel),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}
