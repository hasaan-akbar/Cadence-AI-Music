import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../shared/enums/repeat_mode.dart';
import '../models/track_model.dart';

/// Manages the ordered playback queue, shuffle order preservation, and
/// previous/next navigation indices (SRS FR-PLAY-01, FR-PLAY-03, FR-PLAY-05).
class QueueProvider extends ChangeNotifier {
  final List<TrackModel> _originalQueue = <TrackModel>[];
  final List<TrackModel> _queue = <TrackModel>[];
  int _currentIndex = 0;
  bool _isShuffleEnabled = false;
  bool _isDisposed = false;

  List<TrackModel> get queue => List.unmodifiable(_queue);
  List<TrackModel> get originalQueue => List.unmodifiable(_originalQueue);
  int get currentIndex => _currentIndex;
  bool get isShuffleEnabled => _isShuffleEnabled;
  bool get isEmpty => _queue.isEmpty;
  int get length => _queue.length;

  TrackModel? get currentTrack =>
      (_currentIndex >= 0 && _currentIndex < _queue.length)
      ? _queue[_currentIndex]
      : null;

  bool hasNext(PlayerRepeatMode repeatMode) {
    if (_queue.isEmpty) return false;
    if (repeatMode == PlayerRepeatMode.all ||
        repeatMode == PlayerRepeatMode.one) {
      return _queue.length > 1 || repeatMode == PlayerRepeatMode.one;
    }
    return _currentIndex + 1 < _queue.length;
  }

  bool hasPrevious(PlayerRepeatMode repeatMode) {
    if (_queue.isEmpty) return false;
    if (repeatMode == PlayerRepeatMode.all) return _queue.length > 1;
    return _currentIndex > 0;
  }

  void setQueue(
    List<TrackModel> tracks, {
    int initialIndex = 0,
    bool? shuffle,
    Random? random,
  }) {
    _originalQueue
      ..clear()
      ..addAll(tracks);
    _queue
      ..clear()
      ..addAll(tracks);

    if (tracks.isEmpty) {
      _currentIndex = 0;
    } else {
      _currentIndex = initialIndex.clamp(0, tracks.length - 1);
    }

    if (shuffle != null) {
      _isShuffleEnabled = shuffle;
    }
    if (_isShuffleEnabled && _queue.length > 1) {
      _applyShufflePreservingCurrent(random: random);
    }
    notifyListeners();
  }

  void addToQueue(TrackModel track) {
    _originalQueue.add(track);
    _queue.add(track);
    notifyListeners();
  }

  void insertNext(TrackModel track) {
    if (_queue.isEmpty) {
      addToQueue(track);
      return;
    }
    final insertAt = (_currentIndex + 1).clamp(0, _queue.length);
    _queue.insert(insertAt, track);
    _originalQueue.add(track);
    notifyListeners();
  }

  void moveToIndex(int index) {
    if (_queue.isEmpty) return;
    final clamped = index.clamp(0, _queue.length - 1);
    if (_currentIndex == clamped) return;
    _currentIndex = clamped;
    notifyListeners();
  }

  /// Ensures [track] is tracked as the active item in the queue (either by
  /// focusing an existing match or seeding a single-track queue).
  void syncActiveTrack(TrackModel track) {
    final existingIdx = _queue.indexWhere((t) => t.id == track.id);
    if (existingIdx != -1) {
      if (_currentIndex != existingIdx) {
        _currentIndex = existingIdx;
        notifyListeners();
      }
      return;
    }
    if (_queue.isEmpty) {
      _originalQueue.add(track);
      _queue.add(track);
      _currentIndex = 0;
      notifyListeners();
    }
  }

  /// Advances the queue pointer according to [repeatMode] and returns the next
  /// track, or `null` when the end of the queue is reached.
  TrackModel? advanceNext(PlayerRepeatMode repeatMode) {
    if (_queue.isEmpty) return null;
    if (_currentIndex + 1 < _queue.length) {
      _currentIndex++;
      notifyListeners();
      return _queue[_currentIndex];
    }
    if (repeatMode == PlayerRepeatMode.all) {
      _currentIndex = 0;
      notifyListeners();
      return _queue[_currentIndex];
    }
    return null;
  }

  /// Moves the queue pointer backward according to [repeatMode] and returns the
  /// previous track, or `null` when already at the start with repeat off.
  TrackModel? stepPrevious(PlayerRepeatMode repeatMode) {
    if (_queue.isEmpty) return null;
    if (_currentIndex > 0) {
      _currentIndex--;
      notifyListeners();
      return _queue[_currentIndex];
    }
    if (repeatMode == PlayerRepeatMode.all && _queue.length > 1) {
      _currentIndex = _queue.length - 1;
      notifyListeners();
      return _queue[_currentIndex];
    }
    return null;
  }

  void setShuffle(bool enabled, {Random? random}) {
    if (_isShuffleEnabled == enabled) return;
    _isShuffleEnabled = enabled;

    if (_queue.length > 1) {
      if (enabled) {
        _applyShufflePreservingCurrent(random: random);
      } else {
        final active = currentTrack;
        _queue
          ..clear()
          ..addAll(_originalQueue);
        if (active != null) {
          final restoredIdx = _queue.indexWhere((t) => t.id == active.id);
          _currentIndex = restoredIdx != -1 ? restoredIdx : 0;
        } else {
          _currentIndex = 0;
        }
      }
    }
    notifyListeners();
  }

  /// Restores an exact persisted queue snapshot (order, original pre-shuffle
  /// order, index, and shuffle flag) in a single atomic update.
  void restoreQueueState({
    required List<TrackModel> queue,
    List<TrackModel>? originalQueue,
    required int currentIndex,
    required bool isShuffleEnabled,
  }) {
    _queue
      ..clear()
      ..addAll(queue);
    _originalQueue
      ..clear()
      ..addAll(
        (originalQueue != null && originalQueue.isNotEmpty)
            ? originalQueue
            : queue,
      );
    _currentIndex = queue.isEmpty ? 0 : currentIndex.clamp(0, queue.length - 1);
    _isShuffleEnabled = isShuffleEnabled;
    notifyListeners();
  }

  void removeAt(int index) {
    if (index < 0 || index >= _queue.length) return;
    final removed = _queue.removeAt(index);
    // Remove only the targeted occurrence so duplicate tracks keep their
    // exact remaining positions intact.
    if (!_isShuffleEnabled &&
        index < _originalQueue.length &&
        _originalQueue[index].id == removed.id) {
      _originalQueue.removeAt(index);
    } else {
      final origIdx = _originalQueue.indexWhere((t) => t.id == removed.id);
      if (origIdx != -1) {
        _originalQueue.removeAt(origIdx);
      }
    }
    if (_queue.isEmpty) {
      _currentIndex = 0;
    } else if (index < _currentIndex) {
      _currentIndex--;
    } else if (_currentIndex >= _queue.length) {
      _currentIndex = _queue.length - 1;
    }
    notifyListeners();
  }

  void reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 ||
        oldIndex >= _queue.length ||
        newIndex < 0 ||
        newIndex >= _queue.length ||
        oldIndex == newIndex) {
      return;
    }
    final activeId = currentTrack?.id;
    final item = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, item);
    if (!_isShuffleEnabled) {
      _originalQueue
        ..clear()
        ..addAll(_queue);
    }
    if (activeId != null) {
      final idx = _queue.indexWhere((t) => t.id == activeId);
      if (idx != -1) _currentIndex = idx;
    }
    notifyListeners();
  }

  List<TrackModel> get upcomingTracks {
    if (_queue.isEmpty || _currentIndex + 1 >= _queue.length) {
      return const <TrackModel>[];
    }
    return List<TrackModel>.unmodifiable(_queue.sublist(_currentIndex + 1));
  }

  List<TrackModel> get previousTracks {
    if (_queue.isEmpty || _currentIndex <= 0) {
      return const <TrackModel>[];
    }
    return List<TrackModel>.unmodifiable(_queue.sublist(0, _currentIndex));
  }

  /// Total remaining duration across the active track's remaining time plus
  /// every upcoming track in the queue.
  Duration totalRemainingDuration(Duration activeTrackRemaining) {
    var totalSeconds = activeTrackRemaining.isNegative
        ? 0
        : activeTrackRemaining.inSeconds;
    for (var i = _currentIndex + 1; i < _queue.length; i++) {
      totalSeconds += _queue[i].durationSeconds;
    }
    return Duration(seconds: totalSeconds);
  }

  /// Removes every upcoming track after [currentIndex] while keeping the
  /// currently playing track undisturbed.
  void clearUpcoming() {
    if (_queue.isEmpty || _currentIndex + 1 >= _queue.length) return;
    final removedIds = _queue
        .sublist(_currentIndex + 1)
        .map((t) => t.id)
        .toSet();
    _queue.removeRange(_currentIndex + 1, _queue.length);
    _originalQueue.removeWhere(
      (t) => removedIds.contains(t.id) && t.id != currentTrack?.id,
    );
    notifyListeners();
  }

  void clearQueue() {
    _originalQueue.clear();
    _queue.clear();
    _currentIndex = 0;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (_isDisposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  void _applyShufflePreservingCurrent({Random? random}) {
    final active = currentTrack;
    final rng = random ?? Random();
    if (active == null) {
      _queue.shuffle(rng);
      _currentIndex = 0;
      return;
    }
    final remaining = _queue.where((t) => t.id != active.id).toList()
      ..shuffle(rng);
    _queue
      ..clear()
      ..add(active)
      ..addAll(remaining);
    _currentIndex = 0;
  }
}
