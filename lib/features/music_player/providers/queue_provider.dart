import 'package:flutter/foundation.dart';

import '../models/track_model.dart';

/// Manages the ordered list of upcoming tracks in the playback queue.
class QueueProvider extends ChangeNotifier {
  final List<TrackModel> _queue = <TrackModel>[];
  int _currentIndex = 0;

  List<TrackModel> get queue => List.unmodifiable(_queue);
  int get currentIndex => _currentIndex;
  TrackModel? get currentTrack =>
      (_currentIndex >= 0 && _currentIndex < _queue.length)
      ? _queue[_currentIndex]
      : null;

  void setQueue(List<TrackModel> tracks, {int initialIndex = 0}) {
    _queue
      ..clear()
      ..addAll(tracks);
    _currentIndex = initialIndex;
    notifyListeners();
  }

  void addToQueue(TrackModel track) {
    _queue.add(track);
    notifyListeners();
  }

  void clearQueue() {
    _queue.clear();
    _currentIndex = 0;
    notifyListeners();
  }
}
