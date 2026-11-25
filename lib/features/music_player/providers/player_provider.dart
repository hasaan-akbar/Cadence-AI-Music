import 'package:flutter/foundation.dart';

import '../../../shared/enums/playback_status.dart';
import '../models/playback_state_model.dart';
import '../models/track_model.dart';
import '../repositories/player_repository.dart';

/// Manages active track playback state for UI consumers.
class PlayerProvider extends ChangeNotifier {
  PlayerProvider({PlayerRepository? repository})
    : _repository = repository ?? PlayerRepository();

  final PlayerRepository _repository;

  PlaybackStateModel _state = const PlaybackStateModel();

  PlaybackStateModel get state => _state;

  Future<void> playTrack(TrackModel track) async {
    _state = _state.copyWith(
      currentTrack: track,
      status: PlaybackStatus.loading,
      duration: track.duration,
    );
    notifyListeners();

    await _repository.startPlayback(track);
    _state = _state.copyWith(status: PlaybackStatus.playing);
    notifyListeners();
  }

  Future<void> pause() async {
    await _repository.pausePlayback();
    _state = _state.copyWith(status: PlaybackStatus.paused);
    notifyListeners();
  }
}
