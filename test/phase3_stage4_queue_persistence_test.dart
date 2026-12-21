import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/services/connectivity_service.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_session_storage_service.dart';
import 'package:cadence_ai/features/online_music/models/online_track_model.dart';
import 'package:cadence_ai/features/online_music/services/online_music_service.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockPlaybackService extends PlaybackService {
  _MockPlaybackService()
    : super(
        audioPlayerService: AudioPlayerService(),
        audioSessionService: AudioSessionService(),
      );

  final List<TrackModel> loadedTracks = <TrackModel>[];
  final List<Duration> soughtPositions = <Duration>[];
  int pauseCount = 0;
  int resumeCount = 0;
  int stopCount = 0;
  Object? Function(TrackModel track, int attempt)? errorForTrack;
  int _attempt = 0;

  @override
  Future<Duration?> loadAndPlay(
    TrackModel track, {
    Map<String, String>? headers,
    required double volume,
    required PlayerRepeatMode repeatMode,
  }) async {
    _attempt++;
    loadedTracks.add(track);
    final err = errorForTrack?.call(track, _attempt);
    if (err != null) {
      throw err;
    }
    return track.duration;
  }

  @override
  Future<void> seek(Duration position) async {
    soughtPositions.add(position);
  }

  @override
  Future<void> pause() async {
    pauseCount++;
  }

  @override
  Future<void> resume() async {
    resumeCount++;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }
}

class _StubOnlineMusicService extends OnlineMusicService {
  _StubOnlineMusicService({this.onGetTrackDetails});

  final Future<OnlineTrackModel?> Function(String id)? onGetTrackDetails;
  int getTrackDetailsCalls = 0;

  @override
  Future<OnlineTrackModel?> getTrackDetails(String trackId) async {
    getTrackDetailsCalls++;
    return onGetTrackDetails?.call(trackId);
  }
}

class _DelayedSessionStorage extends PlaybackSessionStorageService {
  _DelayedSessionStorage({
    required super.storageFilePath,
    required this.loadCompleter,
  });

  final Completer<void> loadCompleter;
  int loadCalls = 0;

  @override
  Future<PersistedPlaybackSession?> loadSession() async {
    loadCalls++;
    await loadCompleter.future;
    return super.loadSession();
  }
}

TrackModel _jamendoTrack({
  required String id,
  required String sourceTrackId,
  String title = 'Midnight Echoes',
  String artistName = 'Luna Park',
  String albumTitle = 'Nocturne',
  String audioUrl = 'https://prod-1.storage.jamendo.com/?trackid=1001&format=mp32',
}) {
  return TrackModel(
    id: id,
    title: title,
    artistId: 'artist_$sourceTrackId',
    artistName: artistName,
    albumTitle: albumTitle,
    artworkUrl: 'https://usercontent.jamendo.com?type=album&id=42',
    audioUrl: audioUrl,
    durationSeconds: 225,
    sourceType: AudioSourceType.jamendo,
    sourceTrackId: sourceTrackId,
    genre: 'Electronic',
    releaseDate: '2024-06-15',
    licenseName: 'CC BY-NC-SA 3.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-nc-sa/3.0/',
    shareUrl: 'https://www.jamendo.com/track/$sourceTrackId',
    attributionText: '$title by $artistName — Licensed under CC BY-NC-SA 3.0 (Jamendo)',
  );
}

TrackModel _localTrack({
  required String id,
  required String filePath,
  String title = 'Local Groove',
  String artistName = 'Local Artist',
}) {
  return TrackModel(
    id: id,
    title: title,
    artistId: 'local_artist',
    artistName: artistName,
    albumTitle: 'On Device',
    audioUrl: filePath,
    durationSeconds: 250,
    sourceType: AudioSourceType.local,
    sourceTrackId: id,
  );
}

void main() {
  late Directory tempDir;
  late String sessionPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cadence_stage4_test_');
    sessionPath = '${tempDir.path}${Platform.pathSeparator}session.json';
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('PersistedPlaybackSession serialization, integrity & compatibility', () {
    test('1 & 13. serializes and deserializes queue, duplicates, and Stage 3 metadata', () async {
      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);
      final t1 = _jamendoTrack(id: 'jamendo_1001', sourceTrackId: '1001', title: 'Track A');
      final t2 = _jamendoTrack(id: 'jamendo_1002', sourceTrackId: '1002', title: 'Track B');

      // Duplicate track t1 at index 0 and index 2 must preserve both positions.
      final session = PersistedPlaybackSession(
        queue: <TrackModel>[t1, t2, t1],
        originalQueue: <TrackModel>[t1, t2, t1],
        currentIndex: 2,
        currentTrackId: t1.id,
        positionMs: 65400,
        isShuffleEnabled: true,
        repeatMode: PlayerRepeatMode.all,
        wasPlaying: true,
        contextLabel: 'Late Night Mix',
      );

      await storage.saveSession(session);
      final loaded = await storage.loadSession();

      expect(loaded, isNotNull);
      expect(loaded!.schemaVersion, PersistedPlaybackSession.currentSchemaVersion);
      expect(loaded.queue.length, 3);
      expect(loaded.queue[0].id, 'jamendo_1001');
      expect(loaded.queue[1].id, 'jamendo_1002');
      expect(loaded.queue[2].id, 'jamendo_1001');
      expect(loaded.currentIndex, 2);
      expect(loaded.currentTrackId, 'jamendo_1001');
      expect(loaded.positionMs, 65400);
      expect(loaded.isShuffleEnabled, isTrue);
      expect(loaded.repeatMode, PlayerRepeatMode.all);
      expect(loaded.wasPlaying, isTrue);
      expect(loaded.contextLabel, 'Late Night Mix');

      // Verify Stage 3 metadata & licensing fields survived intact.
      final restored = loaded.queue.first;
      expect(restored.sourceType, AudioSourceType.jamendo);
      expect(restored.isJamendo, isTrue);
      expect(restored.sourceTrackId, '1001');
      expect(restored.genre, 'Electronic');
      expect(restored.releaseDate, '2024-06-15');
      expect(restored.licenseName, 'CC BY-NC-SA 3.0');
      expect(restored.licenseUrl, 'https://creativecommons.org/licenses/by-nc-sa/3.0/');
      expect(restored.shareUrl, 'https://www.jamendo.com/track/1001');
      expect(restored.attributionText, contains('CC BY-NC-SA 3.0'));
    });

    test('14. recovers gracefully from corrupted JSON or non-map payload', () async {
      final file = File(sessionPath);
      await file.writeAsString('{corrupted json ::: not valid');

      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);
      expect(await storage.loadSession(), isNull);

      await file.writeAsString('["unexpected", "list"]');
      expect(await storage.loadSession(), isNull);
    });

    test('15. supports legacy session format missing schemaVersion and originalQueue', () async {
      final legacyPayload = <String, dynamic>{
        'queue': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'jamendo_77',
            'title': 'Legacy Song',
            'artistId': 'art_77',
            'artistName': 'Retro Artist',
            'albumTitle': 'Archive',
            'audioUrl': 'https://prod-1.storage.jamendo.com/?trackid=77&format=mp32',
            'durationSeconds': 200,
          },
        ],
        'currentIndex': 99, // out of bounds -> should clamp to 0
        'positionMs': -50, // negative -> should clamp to 0
        'repeatMode': 'one',
      };
      await File(sessionPath).writeAsString(jsonEncode(legacyPayload));

      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);
      final restored = await storage.loadSession();

      expect(restored, isNotNull);
      expect(restored!.queue.length, 1);
      expect(restored.originalQueue.length, 1);
      expect(restored.currentIndex, 0);
      expect(restored.positionMs, 0);
      expect(restored.repeatMode, PlayerRepeatMode.one);
      expect(restored.wasPlaying, isFalse);
    });
  });

  group('QueueProvider duplicate preservation & state restoration', () {
    test('2. removeAt removes only the targeted duplicate occurrence', () {
      final queue = QueueProvider();
      final a = _jamendoTrack(id: 't1', sourceTrackId: '1', title: 'A');
      final b = _jamendoTrack(id: 't2', sourceTrackId: '2', title: 'B');
      queue.setQueue(<TrackModel>[a, b, a], initialIndex: 0);

      queue.removeAt(2);

      expect(queue.queue.map((t) => t.id).toList(), <String>['t1', 't2']);
      expect(queue.originalQueue.map((t) => t.id).toList(), <String>['t1', 't2']);
    });
  });

  group('PlayerProvider cold-start restoration, intent & recovery', () {
    test('2, 3, 4, 5, 6, 7, 8. restores queue, index, position, shuffle, repeat & paused intent', () async {
      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);
      final t1 = _jamendoTrack(id: 'jamendo_1', sourceTrackId: '1', title: 'One');
      final t2 = _jamendoTrack(id: 'jamendo_2', sourceTrackId: '2', title: 'Two');
      final t3 = _jamendoTrack(id: 'jamendo_3', sourceTrackId: '3', title: 'Three');

      await storage.saveSession(
        PersistedPlaybackSession(
          queue: <TrackModel>[t2, t3, t1],
          originalQueue: <TrackModel>[t1, t2, t3],
          currentIndex: 1,
          currentTrackId: t3.id,
          positionMs: 42000,
          isShuffleEnabled: true,
          repeatMode: PlayerRepeatMode.one,
          wasPlaying: false,
          contextLabel: 'Focus',
        ),
      );

      final playback = _MockPlaybackService();
      final queue = QueueProvider();
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
        sessionStorage: storage,
      );
      addTearDown(() {
        provider.dispose();
        queue.dispose();
      });

      final restored = await provider.restorePersistedSession(
        autoResumeIfWasPlaying: true, // must NOT auto-play because wasPlaying == false
      );

      expect(restored, isTrue);
      expect(queue.queue.map((t) => t.id).toList(), <String>['jamendo_2', 'jamendo_3', 'jamendo_1']);
      expect(queue.currentIndex, 1);
      expect(queue.isShuffleEnabled, isTrue);
      expect(provider.state.currentTrack?.id, 'jamendo_3');
      expect(provider.state.position, const Duration(milliseconds: 42000));
      expect(provider.state.repeatMode, PlayerRepeatMode.one);
      expect(provider.state.status, PlaybackStatus.paused);
      expect(provider.wasPlayingBeforeRestore, isFalse);
      expect(playback.loadedTracks, isEmpty);

      // Toggling shuffle off restores originalQueue order.
      provider.setShuffleEnabled(false);
      expect(queue.queue.map((t) => t.id).toList(), <String>['jamendo_1', 'jamendo_2', 'jamendo_3']);

      // User tapping resume loads the restored track and seeks to 42s.
      await provider.resume();
      expect(playback.loadedTracks.length, 1);
      expect(playback.loadedTracks.first.id, 'jamendo_3');
      expect(playback.soughtPositions, contains(const Duration(milliseconds: 42000)));
    });

    test('9. previously playing session stays paused by default on cold start and records intent', () async {
      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);
      final t1 = _jamendoTrack(id: 'jamendo_10', sourceTrackId: '10', title: 'Active');

      await storage.saveSession(
        PersistedPlaybackSession(
          queue: <TrackModel>[t1],
          originalQueue: <TrackModel>[t1],
          currentIndex: 0,
          currentTrackId: t1.id,
          positionMs: 18000,
          wasPlaying: true,
        ),
      );

      final playback = _MockPlaybackService();
      final queue = QueueProvider();
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
        sessionStorage: storage,
      );
      addTearDown(() {
        provider.dispose();
        queue.dispose();
      });

      final restored = await provider.restorePersistedSession();

      expect(restored, isTrue);
      expect(provider.wasPlayingBeforeRestore, isTrue);
      expect(provider.state.status, PlaybackStatus.paused);
      expect(playback.loadedTracks, isEmpty); // never unexpectedly blasts audio on cold start
    });

    test('10 & 11. restores existing local track and skips deleted local files gracefully', () async {
      final existingFile = File('${tempDir.path}${Platform.pathSeparator}song_ok.mp3');
      await existingFile.writeAsBytes(<int>[1, 2, 3, 4]);
      final missingPath = '${tempDir.path}${Platform.pathSeparator}deleted_song.mp3';

      final missingTrack = _localTrack(id: 'local_missing', filePath: missingPath, title: 'Deleted');
      final okTrack = _localTrack(id: 'local_ok', filePath: existingFile.path, title: 'Still Here');

      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);
      await storage.saveSession(
        PersistedPlaybackSession(
          queue: <TrackModel>[missingTrack, okTrack],
          originalQueue: <TrackModel>[missingTrack, okTrack],
          currentIndex: 0,
          currentTrackId: missingTrack.id,
          positionMs: 15000,
          wasPlaying: false,
        ),
      );

      final playback = _MockPlaybackService();
      final queue = QueueProvider();
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
        sessionStorage: storage,
      );
      addTearDown(() {
        provider.dispose();
        queue.dispose();
      });

      final restored = await provider.restorePersistedSession();

      expect(restored, isTrue);
      // Deleted track at index 0 is skipped cleanly to index 1 without losing the queue.
      expect(queue.queue.length, 2);
      expect(queue.currentIndex, 1);
      expect(provider.state.currentTrack?.id, 'local_ok');
      // Position resets to 0 because we fell back to a different track.
      expect(provider.state.position, Duration.zero);
    });

    test('12. refreshes expired Jamendo URL via Stage 2 recovery when resuming restored session', () async {
      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);
      final expiredTrack = _jamendoTrack(
        id: 'jamendo_555',
        sourceTrackId: '555',
        audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=555&expired=1',
      );
      const freshUrl = 'https://prod-2.storage.jamendo.com/?trackid=555&fresh=1';

      await storage.saveSession(
        PersistedPlaybackSession(
          queue: <TrackModel>[expiredTrack],
          originalQueue: <TrackModel>[expiredTrack],
          currentIndex: 0,
          currentTrackId: expiredTrack.id,
          positionMs: 31000,
          wasPlaying: true,
        ),
      );

      final playback = _MockPlaybackService()
        ..errorForTrack = (track, attempt) {
          if (attempt == 1) {
            return const HttpException('403 Forbidden: expired stream URL');
          }
          return null;
        };

      final onlineService = _StubOnlineMusicService(
        onGetTrackDetails: (id) async {
          expect(id, '555');
          return OnlineTrackModel(
            id: '555',
            sourceTrackId: '555',
            name: expiredTrack.title,
            artistName: expiredTrack.artistName,
            albumName: expiredTrack.albumTitle,
            audioUrl: freshUrl,
            albumImage: expiredTrack.artworkUrl,
            durationSeconds: expiredTrack.durationSeconds,
            source: 'jamendo',
            licenseName: expiredTrack.licenseName,
            licenseUrl: expiredTrack.licenseUrl,
            shareUrl: expiredTrack.shareUrl,
            attributionText: expiredTrack.attributionText,
          );
        },
      );

      final queue = QueueProvider();
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
        onlineMusicService: onlineService,
        sessionStorage: storage,
      );
      addTearDown(() {
        provider.dispose();
        queue.dispose();
      });

      final restored = await provider.restorePersistedSession(
        autoResumeIfWasPlaying: true,
      );

      expect(restored, isTrue);
      expect(onlineService.getTrackDetailsCalls, 1);
      expect(playback.loadedTracks.length, 2);
      expect(playback.loadedTracks.last.audioUrl, freshUrl);
      expect(playback.soughtPositions, contains(const Duration(milliseconds: 31000)));
      // Stage 3 metadata remains preserved after URL refresh.
      expect(provider.state.currentTrack?.licenseName, 'CC BY-NC-SA 3.0');
    });

    test('16 & 18. concurrent restoration protection and queue clearing during restoration', () async {
      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);
      final t1 = _jamendoTrack(id: 'jamendo_88', sourceTrackId: '88');
      await storage.saveSession(
        PersistedPlaybackSession(
          queue: <TrackModel>[t1],
          originalQueue: <TrackModel>[t1],
          currentIndex: 0,
          currentTrackId: t1.id,
          positionMs: 12000,
        ),
      );

      final completer = Completer<void>();
      final delayedStorage = _DelayedSessionStorage(
        storageFilePath: sessionPath,
        loadCompleter: completer,
      );
      final playback = _MockPlaybackService();
      final queue = QueueProvider();
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
        sessionStorage: delayedStorage,
      );
      addTearDown(() {
        provider.dispose();
        queue.dispose();
      });

      // Launch two concurrent restoration attempts.
      final f1 = provider.restorePersistedSession();
      final f2 = provider.restorePersistedSession();

      // Clear queue while restoration is still in flight.
      await provider.clearPlaybackQueue();
      completer.complete();

      final results = await Future.wait<bool>(<Future<bool>>[f1, f2]);
      expect(delayedStorage.loadCalls, 1); // single-flight prevented duplicate load
      expect(results[0], isFalse); // cancelled by clearPlaybackQueue load token
      expect(results[1], isFalse);
      expect(queue.queue, isEmpty);
      expect(provider.state.currentTrack, isNull);
      expect(await File(sessionPath).exists(), isFalse);
    });

    test('17. rapid track switching persists the latest track without stale overwrite', () async {
      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);
      final playback = _MockPlaybackService();
      final queue = QueueProvider();
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
        sessionStorage: storage,
      );
      addTearDown(() {
        provider.dispose();
        queue.dispose();
      });

      final t1 = _jamendoTrack(id: 'jamendo_1', sourceTrackId: '1', title: 'First');
      final t2 = _jamendoTrack(id: 'jamendo_2', sourceTrackId: '2', title: 'Second');
      final t3 = _jamendoTrack(id: 'jamendo_3', sourceTrackId: '3', title: 'Third');
      final list = <TrackModel>[t1, t2, t3];

      await provider.playTrack(t1, queue: list);
      await provider.playTrack(t2, queue: list);
      await provider.playTrack(t3, queue: list);
      await provider.persistSessionNow();

      final saved = await storage.loadSession();
      expect(saved, isNotNull);
      expect(saved!.currentTrackId, 'jamendo_3');
      expect(saved.currentIndex, 2);
      expect(saved.queue.length, 3);
    });

    test('19. network failure during online restoration preserves position and recovers on reconnect', () async {
      final storage = PlaybackSessionStorageService(storageFilePath: sessionPath);
      final t1 = _jamendoTrack(id: 'jamendo_900', sourceTrackId: '900', title: 'Offline Track');

      await storage.saveSession(
        PersistedPlaybackSession(
          queue: <TrackModel>[t1],
          originalQueue: <TrackModel>[t1],
          currentIndex: 0,
          currentTrackId: t1.id,
          positionMs: 27000,
          wasPlaying: true,
        ),
      );

      final connectivity = ConnectivityService(
        lookupOverride: (_) async => false,
      )..reportConnectivity(false);
      addTearDown(connectivity.dispose);

      var failNetwork = true;
      final playback = _MockPlaybackService()
        ..errorForTrack = (track, attempt) {
          if (failNetwork) {
            return const SocketException('Failed host lookup: prod-1.storage.jamendo.com');
          }
          return null;
        };

      final queue = QueueProvider();
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
        connectivityService: connectivity,
        sessionStorage: storage,
      );
      addTearDown(() {
        provider.dispose();
        queue.dispose();
      });

      await provider.restorePersistedSession(autoResumeIfWasPlaying: true);
      expect(provider.state.currentTrack?.id, 'jamendo_900');
      expect(provider.state.position, const Duration(milliseconds: 27000));
      expect(provider.state.errorMessage, isNotNull);

      // Network returns -> Stage 2 reconnect recovery resumes at saved position.
      failNetwork = false;
      connectivity.reportConnectivity(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(playback.loadedTracks.length, greaterThanOrEqualTo(2));
      expect(playback.soughtPositions, contains(const Duration(milliseconds: 27000)));
    });
  });
}
