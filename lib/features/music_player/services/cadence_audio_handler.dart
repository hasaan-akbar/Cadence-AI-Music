import 'dart:async';
import 'dart:io' show Platform;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import '../../../core/utils/logger.dart';
import '../../../shared/enums/playback_status.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../models/playback_state_model.dart';
import '../models/track_model.dart';

/// Transport callbacks invoked when the user interacts with Android's media
/// notification, lock screen controls, Bluetooth headset, or hardware buttons.
class MediaTransportCallbacks {
  const MediaTransportCallbacks({
    required this.onPlay,
    required this.onPause,
    required this.onSkipToNext,
    required this.onSkipToPrevious,
    required this.onSeek,
    required this.onStop,
    this.onSetRepeatMode,
    this.onSetShuffleEnabled,
    this.onSkipToQueueIndex,
  });

  final Future<void> Function() onPlay;
  final Future<void> Function() onPause;
  final Future<void> Function() onSkipToNext;
  final Future<void> Function() onSkipToPrevious;
  final Future<void> Function(Duration position) onSeek;
  final Future<void> Function() onStop;
  final Future<void> Function(PlayerRepeatMode mode)? onSetRepeatMode;
  final void Function(bool enabled)? onSetShuffleEnabled;
  final Future<void> Function(int index)? onSkipToQueueIndex;
}

/// Abstraction bridging [PlayerProvider] with the native Android `MediaSession`
/// foreground playback service (allowing full unit testing without platform
/// channels).
abstract class BackgroundMediaBridge {
  void bindCallbacks(MediaTransportCallbacks callbacks);
  void unbindCallbacks();

  void syncMediaItem({
    required TrackModel? track,
    required List<TrackModel> queueTracks,
    Uri? artUri,
    Duration? durationOverride,
  });

  void syncPlaybackState({
    required PlaybackStateModel state,
    required bool hasNext,
    required bool hasPrevious,
    int? queueIndex,
  });

  void clearSession();
}

/// Native Android `MediaSession` & Foreground Media Playback Service handler
/// powered by `audio_service`.
///
/// Keeps audio alive when Cadence AI is minimized, switched away from, or the
/// device screen is locked, and keeps Android notification shade controls, lock
/// screen media controls, and Flutter's [PlayerProvider] bidirectionally synced.
class CadenceAudioHandler extends BaseAudioHandler
    with SeekHandler
    implements BackgroundMediaBridge {
  CadenceAudioHandler();

  static const String notificationChannelId =
      'com.cadenceai.music.channel.audio';
  static const String notificationChannelName = 'Cadence AI Playback';
  static const String notificationChannelDescription =
      'Background music playback, media notification, and lock screen controls.';

  static CadenceAudioHandler? _instance;
  static Future<CadenceAudioHandler?>? _initFuture;

  /// Active singleton handler initialized during app startup (null on
  /// unsupported platforms or headless tests).
  static CadenceAudioHandler? get instance => _instance;

  MediaTransportCallbacks? _callbacks;

  /// Initializes the native Android foreground media service and `MediaSession`
  /// once at app startup. Concurrent calls share the same single initialization
  /// future so duplicate MediaSessions or foreground services are never created.
  static Future<CadenceAudioHandler?> init() async {
    if (_instance != null) return _instance;
    if (_initFuture != null) return _initFuture;
    if (kIsWeb || Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }
    if (!Platform.isAndroid && !Platform.isIOS && !Platform.isMacOS) {
      return null;
    }

    final future = _initInternal();
    _initFuture = future;
    try {
      return await future;
    } finally {
      if (_instance == null) {
        _initFuture = null;
      }
    }
  }

  static Future<CadenceAudioHandler?> _initInternal() async {
    try {
      final handler = await AudioService.init<CadenceAudioHandler>(
        builder: () => CadenceAudioHandler(),
        config: const AudioServiceConfig(
          androidNotificationChannelId: notificationChannelId,
          androidNotificationChannelName: notificationChannelName,
          androidNotificationChannelDescription: notificationChannelDescription,
          androidNotificationIcon: 'drawable/ic_stat_cadence',
          androidNotificationOngoing: false,
          androidStopForegroundOnPause: true,
          androidShowNotificationBadge: false,
          notificationColor: Color(0xFF13121C),
          artDownscaleWidth: 512,
          artDownscaleHeight: 512,
          fastForwardInterval: Duration(seconds: 10),
          rewindInterval: Duration(seconds: 10),
        ),
      );
      _instance = handler;
      AppLogger.info(
        'Native background MediaSession service initialized.',
        tag: 'CadenceAudioHandler',
      );
      return handler;
    } on MissingPluginException {
      AppLogger.warning(
        'audio_service plugin unavailable on this platform; continuing without native media controls.',
        tag: 'CadenceAudioHandler',
      );
      return null;
    } catch (e, st) {
      AppLogger.error(
        'Failed to initialize background audio service: $e',
        tag: 'CadenceAudioHandler',
        error: e,
        stackTrace: st,
      );
      return null;
    }
  }

  @override
  void bindCallbacks(MediaTransportCallbacks callbacks) {
    _callbacks = callbacks;
  }

  @override
  void unbindCallbacks() {
    _callbacks = null;
  }

  @override
  void syncMediaItem({
    required TrackModel? track,
    required List<TrackModel> queueTracks,
    Uri? artUri,
    Duration? durationOverride,
  }) {
    try {
      if (track == null) {
        mediaItem.add(null);
        queue.add(const <MediaItem>[]);
        return;
      }

      final mappedQueue = queueTracks
          .map(
            (item) => _toMediaItem(
              item,
              artUri: item.id == track.id ? artUri : _quickArtUri(item),
              durationOverride: item.id == track.id ? durationOverride : null,
            ),
          )
          .toList(growable: false);
      queue.add(mappedQueue);
      mediaItem.add(
        _toMediaItem(track, artUri: artUri, durationOverride: durationOverride),
      );
    } catch (e) {
      AppLogger.warning(
        'Failed to publish media item metadata to MediaSession: $e',
        tag: 'CadenceAudioHandler',
      );
    }
  }

  @override
  void syncPlaybackState({
    required PlaybackStateModel state,
    required bool hasNext,
    required bool hasPrevious,
    int? queueIndex,
  }) {
    try {
      final track = state.currentTrack;
      if (track == null && state.status == PlaybackStatus.idle) {
        clearSession();
        return;
      }

      final isPlaying = state.status == PlaybackStatus.playing;
      final controls = <MediaControl>[
        MediaControl.skipToPrevious,
        isPlaying ? MediaControl.pause : MediaControl.play,
        MediaControl.skipToNext,
        MediaControl.stop,
      ];

      final systemActions = <MediaAction>{
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
        MediaAction.playPause,
        MediaAction.play,
        MediaAction.pause,
        MediaAction.stop,
        if (hasNext) MediaAction.skipToNext,
        if (hasPrevious) MediaAction.skipToPrevious,
      };

      playbackState.add(
        PlaybackState(
          controls: controls,
          systemActions: systemActions,
          androidCompactActionIndices: const <int>[0, 1, 2],
          processingState: _mapProcessingState(state.status),
          playing: isPlaying,
          updatePosition: state.position,
          bufferedPosition: state.bufferedPosition,
          speed: isPlaying ? 1.0 : 0.0,
          queueIndex: queueIndex,
          repeatMode: _mapRepeatMode(state.repeatMode),
          shuffleMode: state.isShuffleEnabled
              ? AudioServiceShuffleMode.all
              : AudioServiceShuffleMode.none,
          errorMessage: state.status == PlaybackStatus.error
              ? state.errorMessage
              : null,
        ),
      );
    } catch (e) {
      AppLogger.warning(
        'Failed to publish playback state to MediaSession: $e',
        tag: 'CadenceAudioHandler',
      );
    }
  }

  @override
  void clearSession() {
    try {
      mediaItem.add(null);
      queue.add(const <MediaItem>[]);
      playbackState.add(
        PlaybackState(
          controls: const <MediaControl>[],
          processingState: AudioProcessingState.idle,
          playing: false,
          updatePosition: Duration.zero,
          bufferedPosition: Duration.zero,
          speed: 0.0,
        ),
      );
    } catch (e) {
      AppLogger.warning(
        'Failed to clear MediaSession state: $e',
        tag: 'CadenceAudioHandler',
      );
    }
  }

  // ── Inbound transport actions from Notification / Lock Screen / Bluetooth ──

  @override
  Future<void> play() async {
    AppLogger.info('MediaSession command: play', tag: 'CadenceAudioHandler');
    await _callbacks?.onPlay();
  }

  @override
  Future<void> pause() async {
    AppLogger.info('MediaSession command: pause', tag: 'CadenceAudioHandler');
    await _callbacks?.onPause();
  }

  @override
  Future<void> skipToNext() async {
    AppLogger.info(
      'MediaSession command: skipToNext',
      tag: 'CadenceAudioHandler',
    );
    await _callbacks?.onSkipToNext();
  }

  @override
  Future<void> skipToPrevious() async {
    AppLogger.info(
      'MediaSession command: skipToPrevious',
      tag: 'CadenceAudioHandler',
    );
    await _callbacks?.onSkipToPrevious();
  }

  @override
  Future<void> seek(Duration position) async {
    await _callbacks?.onSeek(position);
  }

  @override
  Future<void> stop() async {
    AppLogger.info('MediaSession command: stop', tag: 'CadenceAudioHandler');
    await _callbacks?.onStop();
    clearSession();
    await super.stop();
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    await _callbacks?.onSkipToQueueIndex?.call(index);
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    final mapped = switch (repeatMode) {
      AudioServiceRepeatMode.one => PlayerRepeatMode.one,
      AudioServiceRepeatMode.all ||
      AudioServiceRepeatMode.group => PlayerRepeatMode.all,
      AudioServiceRepeatMode.none => PlayerRepeatMode.off,
    };
    await _callbacks?.onSetRepeatMode?.call(mapped);
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    final enabled = shuffleMode != AudioServiceShuffleMode.none;
    _callbacks?.onSetShuffleEnabled?.call(enabled);
  }

  @override
  Future<void> onNotificationDeleted() async {
    // User explicitly dismissed the paused media notification: cleanly stop.
    await stop();
  }

  @override
  Future<void> onTaskRemoved() async {
    // If paused when swiped out of Recents, release the service cleanly.
    // If actively playing, allow background audio playback to continue.
    if (!playbackState.value.playing) {
      await stop();
    }
  }

  static MediaItem _toMediaItem(
    TrackModel track, {
    Uri? artUri,
    Duration? durationOverride,
  }) {
    final album = (track.albumTitle != null && track.albumTitle!.trim().isNotEmpty)
        ? track.albumTitle!.trim()
        : (track.isLocal ? 'Local Music' : 'Cadence AI');
    final effectiveDuration =
        (durationOverride != null && durationOverride > Duration.zero)
        ? durationOverride
        : (track.duration > Duration.zero ? track.duration : null);
    return MediaItem(
      id: track.id,
      title: track.title.trim().isNotEmpty ? track.title.trim() : 'Untitled Track',
      artist: track.artistName.trim().isNotEmpty
          ? track.artistName.trim()
          : 'Unknown Artist',
      album: album,
      duration: effectiveDuration,
      artUri: artUri,
      extras: <String, dynamic>{
        'sourceType': track.sourceType.code,
        'audioUrl': track.audioUrl,
      },
    );
  }

  static Uri? _quickArtUri(TrackModel track) {
    final raw = track.artworkUrl?.trim();
    if (raw == null || raw.isEmpty) return null;
    if (raw.startsWith('http://') ||
        raw.startsWith('https://') ||
        raw.startsWith('file://') ||
        raw.startsWith('content://')) {
      return Uri.tryParse(raw);
    }
    if (raw.startsWith('/')) {
      if (raw.startsWith('/api/') || raw.startsWith('/ai/')) return null;
      return Uri.file(raw);
    }
    return null;
  }

  static AudioProcessingState _mapProcessingState(PlaybackStatus status) {
    return switch (status) {
      PlaybackStatus.idle => AudioProcessingState.idle,
      PlaybackStatus.loading => AudioProcessingState.loading,
      PlaybackStatus.buffering => AudioProcessingState.buffering,
      PlaybackStatus.playing || PlaybackStatus.paused =>
        AudioProcessingState.ready,
      PlaybackStatus.completed => AudioProcessingState.completed,
      PlaybackStatus.error => AudioProcessingState.error,
    };
  }

  static AudioServiceRepeatMode _mapRepeatMode(PlayerRepeatMode mode) {
    return switch (mode) {
      PlayerRepeatMode.off => AudioServiceRepeatMode.none,
      PlayerRepeatMode.all => AudioServiceRepeatMode.all,
      PlayerRepeatMode.one => AudioServiceRepeatMode.one,
    };
  }
}
