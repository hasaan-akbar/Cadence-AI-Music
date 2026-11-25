/// Represents the lifecycle state of the audio player.
enum PlaybackStatus {
  idle,
  loading,
  playing,
  paused,
  buffering,
  completed,
  error;

  bool get isActive => this == playing || this == buffering;
}
