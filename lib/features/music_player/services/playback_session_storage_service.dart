import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute, kIsWeb;

import '../../../core/utils/logger.dart';
import '../../../shared/enums/repeat_mode.dart';
import '../../local_music/services/local_music_platform_channel.dart';
import '../models/track_model.dart';

/// Immutable, versioned snapshot of the user's on-device playback session.
///
/// Stored strictly locally in app-private storage (never uploaded to MongoDB
/// Atlas and never containing JWT tokens, passwords, or audio file binaries).
class PersistedPlaybackSession {
  const PersistedPlaybackSession({
    this.schemaVersion = currentSchemaVersion,
    required this.queue,
    this.originalQueue = const <TrackModel>[],
    required this.currentIndex,
    this.currentTrackId,
    this.positionMs = 0,
    this.isShuffleEnabled = false,
    this.repeatMode = PlayerRepeatMode.off,
    this.wasPlaying = false,
    this.contextLabel,
    this.savedAt,
  });

  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final List<TrackModel> queue;
  final List<TrackModel> originalQueue;
  final int currentIndex;
  final String? currentTrackId;
  final int positionMs;
  final bool isShuffleEnabled;
  final PlayerRepeatMode repeatMode;
  final bool wasPlaying;
  final String? contextLabel;
  final DateTime? savedAt;

  bool get isEmpty => queue.isEmpty;

  Duration get position => Duration(milliseconds: positionMs < 0 ? 0 : positionMs);

  TrackModel? get currentTrack {
    if (queue.isEmpty) return null;
    if (currentIndex >= 0 && currentIndex < queue.length) {
      return queue[currentIndex];
    }
    if (currentTrackId != null && currentTrackId!.isNotEmpty) {
      for (final track in queue) {
        if (track.id == currentTrackId) return track;
      }
    }
    return queue.first;
  }

  static bool _sameTrackOrder(List<TrackModel> a, List<TrackModel> b) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id) return false;
    }
    return true;
  }

  static Map<String, dynamic> _serializeTrackForPersistence(TrackModel track) {
    final map = track.toMap();
    // Never persist temporary Audius CDN stream URLs; always store the stable
    // backend resolver path so playback resolves a fresh stream on demand.
    if (track.isAudius) {
      final rawId =
          (track.sourceTrackId != null && track.sourceTrackId!.trim().isNotEmpty)
          ? track.sourceTrackId!.trim()
          : track.id.replaceFirst('audius_', '').trim();
      if (rawId.isNotEmpty) {
        map['audioUrl'] = '/api/v1/music/online/audius/tracks/$rawId/stream';
      }
    }
    return map;
  }

  Map<String, dynamic> toMap() {
    final queueMaps = queue
        .map(_serializeTrackForPersistence)
        .toList(growable: false);
    final includeOriginal =
        originalQueue.isNotEmpty && !_sameTrackOrder(originalQueue, queue);
    return <String, dynamic>{
      'schemaVersion': schemaVersion,
      'queue': queueMaps,
      if (includeOriginal)
        'originalQueue': originalQueue
            .map(_serializeTrackForPersistence)
            .toList(growable: false),
      'currentIndex': currentIndex,
      'currentTrackId': currentTrackId,
      'positionMs': positionMs < 0 ? 0 : positionMs,
      'isShuffleEnabled': isShuffleEnabled,
      'repeatMode': repeatMode.name,
      'wasPlaying': wasPlaying,
      if (contextLabel != null && contextLabel!.trim().isNotEmpty)
        'contextLabel': contextLabel!.trim(),
      'savedAt': (savedAt ?? DateTime.now().toUtc()).toUtc().toIso8601String(),
    };
  }

  /// Parses a persisted session map safely, supporting legacy formats (missing
  /// `schemaVersion` or `originalQueue`) and clamping invalid indices/positions.
  static PersistedPlaybackSession? fromMap(Map<String, dynamic> map) {
    final rawQueue = map['queue'];
    if (rawQueue is! List) return null;

    final parsedQueue = rawQueue
        .whereType<Map<dynamic, dynamic>>()
        .map((e) => TrackModel.fromMap(Map<String, dynamic>.from(e)))
        .where((t) => t.id.isNotEmpty && t.audioUrl.isNotEmpty)
        .toList(growable: false);

    if (parsedQueue.isEmpty) return null;

    final rawOriginal = map['originalQueue'];
    final parsedOriginal = rawOriginal is List
        ? rawOriginal
              .whereType<Map<dynamic, dynamic>>()
              .map((e) => TrackModel.fromMap(Map<String, dynamic>.from(e)))
              .where((t) => t.id.isNotEmpty && t.audioUrl.isNotEmpty)
              .toList(growable: false)
        : parsedQueue;

    final rawIndex = (map['currentIndex'] as num?)?.toInt() ?? 0;
    final clampedIndex = rawIndex.clamp(0, parsedQueue.length - 1);
    final rawTrackId = (map['currentTrackId'] as String?)?.trim();
    final effectiveTrackId =
        (rawTrackId != null && rawTrackId.isNotEmpty)
        ? rawTrackId
        : parsedQueue[clampedIndex].id;

    final rawPosMs = (map['positionMs'] as num?)?.toInt() ?? 0;
    final safePosMs = rawPosMs < 0 ? 0 : rawPosMs;

    final rawRepeat = (map['repeatMode'] as String?)?.trim().toLowerCase();
    final repeatMode = switch (rawRepeat) {
      'all' => PlayerRepeatMode.all,
      'one' => PlayerRepeatMode.one,
      _ => PlayerRepeatMode.off,
    };

    final rawSavedAt = map['savedAt'];
    final savedAt = rawSavedAt is String
        ? DateTime.tryParse(rawSavedAt)?.toUtc()
        : null;

    return PersistedPlaybackSession(
      schemaVersion:
          (map['schemaVersion'] as num?)?.toInt() ?? currentSchemaVersion,
      queue: List<TrackModel>.unmodifiable(parsedQueue),
      originalQueue: List<TrackModel>.unmodifiable(
        parsedOriginal.isNotEmpty ? parsedOriginal : parsedQueue,
      ),
      currentIndex: clampedIndex,
      currentTrackId: effectiveTrackId,
      positionMs: safePosMs,
      isShuffleEnabled: map['isShuffleEnabled'] as bool? ?? false,
      repeatMode: repeatMode,
      wasPlaying: map['wasPlaying'] as bool? ?? false,
      contextLabel: (map['contextLabel'] as String?)?.trim(),
      savedAt: savedAt,
    );
  }
}

/// Local atomic JSON persistence service for [PersistedPlaybackSession].
///
/// Reuses the app-private Android storage directory (`LocalMusicPlatformGateway`)
/// with `.tmp` write-and-rename atomicity and serialized write ordering so an
/// older async write can never overwrite a newer session snapshot.
class PlaybackSessionStorageService {
  PlaybackSessionStorageService({
    this._gateway,
    String? storageFilePath,
  }) : _explicitStorageFilePath = storageFilePath;

  static const String _sessionFileName = 'cadence_playback_session_v1.json';

  final LocalMusicPlatformGateway? _gateway;
  final String? _explicitStorageFilePath;
  String? _cachedFilePath;
  Future<void> _writeChain = Future<void>.value();
  int _writeSequence = 0;

  bool get _isHeadlessTestWithoutExplicitPath =>
      _explicitStorageFilePath == null &&
      Platform.environment.containsKey('FLUTTER_TEST');

  /// Loads and validates the last saved [PersistedPlaybackSession], returning
  /// `null` if no session exists or if persisted data is corrupted.
  Future<PersistedPlaybackSession?> loadSession() async {
    if (_isHeadlessTestWithoutExplicitPath || kIsWeb) return null;
    final file = await _resolveStorageFile();
    if (file == null || !await file.exists()) return null;

    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return PersistedPlaybackSession.fromMap(decoded);
    } catch (e) {
      AppLogger.warning(
        'Failed to decode persisted playback session; ignoring corrupted data: ${e.runtimeType}',
        tag: 'PlaybackSessionStorage',
      );
      return null;
    }
  }

  /// Atomically persists [session] on-device, serializing writes so out-of-order
  /// async completions cannot overwrite a newer snapshot.
  Future<void> saveSession(PersistedPlaybackSession session) {
    if (_isHeadlessTestWithoutExplicitPath || kIsWeb) {
      return Future<void>.value();
    }
    final seq = ++_writeSequence;
    _writeChain = _writeChain.then((_) async {
      if (seq != _writeSequence) return;
      final file = await _resolveStorageFile();
      if (file == null) return;
      try {
        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }
        final sessionMap = session.toMap();
        final encoded = session.queue.length >= 25
            ? await compute(_encodePlaybackSessionJson, sessionMap)
            : jsonEncode(sessionMap);
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(encoded, flush: true);
        if (seq != _writeSequence) {
          if (await tmp.exists()) {
            await tmp.delete();
          }
          return;
        }
        if (await file.exists()) {
          await file.delete();
        }
        await tmp.rename(file.path);
      } catch (e) {
        AppLogger.warning(
          'Failed to persist playback session: ${e.runtimeType}',
          tag: 'PlaybackSessionStorage',
        );
      }
    });
    return _writeChain;
  }

  /// Deletes any persisted playback session from device storage.
  Future<void> clearSession() {
    if (_isHeadlessTestWithoutExplicitPath || kIsWeb) {
      return Future<void>.value();
    }
    final seq = ++_writeSequence;
    _writeChain = _writeChain.then((_) async {
      if (seq != _writeSequence) return;
      final file = await _resolveStorageFile();
      if (file == null) return;
      try {
        if (await file.exists()) {
          await file.delete();
        }
        final tmp = File('${file.path}.tmp');
        if (await tmp.exists()) {
          await tmp.delete();
        }
      } catch (e) {
        AppLogger.warning(
          'Failed to clear persisted playback session: ${e.runtimeType}',
          tag: 'PlaybackSessionStorage',
        );
      }
    });
    return _writeChain;
  }

  Future<File?> _resolveStorageFile() async {
    if (_cachedFilePath != null) return File(_cachedFilePath!);
    final explicit = _explicitStorageFilePath?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      _cachedFilePath = explicit;
      return File(explicit);
    }
    try {
      final gw = _gateway ?? LocalMusicPlatformChannel();
      final dir = await gw.getStorageDirectory();
      if (dir != null && dir.trim().isNotEmpty) {
        _cachedFilePath = '${dir.trim()}${Platform.pathSeparator}$_sessionFileName';
        return File(_cachedFilePath!);
      }
    } catch (_) {
      // Fallback to system temp directory on desktop/unsupported targets.
    }
    _cachedFilePath =
        '${Directory.systemTemp.path}${Platform.pathSeparator}$_sessionFileName';
    return File(_cachedFilePath!);
  }
}

/// Top-level isolate helper to offload large queue JSON serialization from the
/// Flutter UI isolate.
String _encodePlaybackSessionJson(Map<String, dynamic> sessionMap) {
  return jsonEncode(sessionMap);
}
