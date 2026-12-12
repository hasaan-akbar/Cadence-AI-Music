/// Repeat playback modes supported by the Cadence AI player (SRS FR-PLAY-03).
enum PlayerRepeatMode {
  off,
  all,
  one;

  PlayerRepeatMode get next {
    switch (this) {
      case PlayerRepeatMode.off:
        return PlayerRepeatMode.all;
      case PlayerRepeatMode.all:
        return PlayerRepeatMode.one;
      case PlayerRepeatMode.one:
        return PlayerRepeatMode.off;
    }
  }

  String get label {
    switch (this) {
      case PlayerRepeatMode.off:
        return 'Repeat Off';
      case PlayerRepeatMode.all:
        return 'Repeat All';
      case PlayerRepeatMode.one:
        return 'Repeat One';
    }
  }
}
