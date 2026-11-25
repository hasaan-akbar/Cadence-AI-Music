import '../models/track_model.dart';

/// Low-level service responsible for audio engine playback commands.
class AudioPlayerService {
  const AudioPlayerService();

  Future<void> loadTrack(TrackModel track) async {}

  Future<void> play() async {}

  Future<void> pause() async {}

  Future<void> seek(Duration position) async {}

  Future<void> setVolume(double volume) async {}

  Future<void> stop() async {}
}
