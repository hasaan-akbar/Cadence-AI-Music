import 'dart:async';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/services/connectivity_service.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/media_artwork_cache_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/features/music_player/services/stream_security_policy.dart';
import 'package:cadence_ai/features/online_music/models/online_track_model.dart';
import 'package:cadence_ai/features/online_music/services/online_music_service.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter_test/flutter_test.dart';

class _CapturingPlaybackService extends PlaybackService {
  _CapturingPlaybackService()
    : super(
        audioPlayerService: AudioPlayerService(),
        audioSessionService: AudioSessionService(),
      );

  final List<TrackModel> loadedTracks = <TrackModel>[];
  final List<Map<String, String>?> capturedHeaders = <Map<String, String>?>[];
  final List<Duration> soughtPositions = <Duration>[];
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
    capturedHeaders.add(headers);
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
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {}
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

void main() {
  group('StreamSecurityPolicy — Authorization Header Isolation & Redirects', () {
    const prodBackend = 'https://cadence-ai-music.onrender.com';

    test('strictly validates trusted backend origin and rejects prefix-spoofed external hosts', () {
      expect(
        StreamSecurityPolicy.isTrustedBackendOrigin(
          Uri.parse('$prodBackend/api/v1/media/trk_1/stream'),
          backendBaseUrl: prodBackend,
        ),
        isTrue,
      );
      // Prefix spoofing attack must be rejected!
      expect(
        StreamSecurityPolicy.isTrustedBackendOrigin(
          Uri.parse('https://cadence-ai-music.onrender.com.evil.com/stream.mp3'),
          backendBaseUrl: prodBackend,
        ),
        isFalse,
      );
      expect(
        StreamSecurityPolicy.isTrustedBackendOrigin(
          Uri.parse('https://prod-1.storage.jamendo.com/?trackid=123&format=mp32'),
          backendBaseUrl: prodBackend,
        ),
        isFalse,
      );
      expect(
        StreamSecurityPolicy.isTrustedBackendOrigin(
          Uri.parse('http://cadence-ai-music.onrender.com/api/v1/media/trk_1/stream'),
          backendBaseUrl: prodBackend,
        ),
        isFalse,
      );
    });

    test('strips private credentials for external/Jamendo hosts while preserving safe headers', () {
      final raw = <String, String>{
        'Authorization': 'Bearer super.secret.jwt',
        'Cookie': 'sid=secret',
        'X-Refresh-Token': 'refresh_secret',
        'Range': 'bytes=0-1024',
      };

      final jamendoFiltered = StreamSecurityPolicy.filterHeadersForUri(
        Uri.parse('https://prod-1.storage.jamendo.com/?trackid=123'),
        raw,
        backendBaseUrl: prodBackend,
      );
      expect(jamendoFiltered, isNotNull);
      expect(jamendoFiltered!.containsKey('Authorization'), isFalse);
      expect(jamendoFiltered.containsKey('Cookie'), isFalse);
      expect(jamendoFiltered.containsKey('X-Refresh-Token'), isFalse);
      expect(jamendoFiltered['Range'], 'bytes=0-1024');

      final backendFiltered = StreamSecurityPolicy.filterHeadersForUri(
        Uri.parse('$prodBackend/api/v1/media/trk_1/stream'),
        raw,
        backendBaseUrl: prodBackend,
      );
      expect(backendFiltered!['Authorization'], 'Bearer super.secret.jwt');
    });

    test('rejects insecure HTTP or non-Jamendo URLs for Jamendo tracks', () {
      expect(
        () => StreamSecurityPolicy.validateStreamUri(
          Uri.parse('http://prod-1.storage.jamendo.com/?trackid=123'),
          isLocal: false,
          isJamendo: true,
        ),
        throwsFormatException,
      );
      expect(
        () => StreamSecurityPolicy.validateStreamUri(
          Uri.parse('https://evil.example.com/audio.mp3'),
          isLocal: false,
          isJamendo: true,
        ),
        throwsFormatException,
      );
      expect(
        () => StreamSecurityPolicy.validateStreamUri(
          Uri.parse('https://prod-1.storage.jamendo.com/?trackid=123'),
          isLocal: false,
          isJamendo: true,
        ),
        returnsNormally,
      );
    });

    test('PlayerRepository never attaches Authorization header to local, Jamendo, or spoofed external tracks', () async {
      final playback = _CapturingPlaybackService();
      final repo = PlayerRepository(
        playbackService: playback,
        apiClient: ApiClient(baseUrl: prodBackend),
      );
      addTearDown(repo.dispose);

      // 1. Local track -> no Authorization header.
      await repo.startPlayback(
        const TrackModel(
          id: 'loc_1',
          title: 'Local',
          artistId: 'a1',
          artistName: 'Artist',
          audioUrl: 'content://media/external/audio/media/42',
          sourceType: AudioSourceType.local,
        ),
        accessToken: 'secret.jwt.token',
      );
      expect(playback.capturedHeaders.last, isNull);

      // 2. Jamendo track -> no Authorization header.
      await repo.startPlayback(
        const TrackModel(
          id: 'jamendo_101',
          title: 'Jamendo Track',
          artistId: 'a2',
          artistName: 'Artist',
          audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=101&format=mp32',
          sourceType: AudioSourceType.jamendo,
        ),
        accessToken: 'secret.jwt.token',
      );
      expect(playback.capturedHeaders.last, isNull);

      // 3. Prefix-spoofed external host -> no Authorization header.
      await repo.startPlayback(
        const TrackModel(
          id: 'spoof_1',
          title: 'Spoofed',
          artistId: 'a3',
          artistName: 'Artist',
          audioUrl: 'https://cadence-ai-music.onrender.com.evil.com/stream.mp3',
          sourceType: AudioSourceType.online,
        ),
        accessToken: 'secret.jwt.token',
      );
      expect(playback.capturedHeaders.last, isNull);

      // 4. Trusted Cadence backend stream -> retains Authorization header.
      await repo.startPlayback(
        const TrackModel(
          id: 'cad_1',
          title: 'Backend Track',
          artistId: 'a4',
          artistName: 'Artist',
          audioUrl: '$prodBackend/api/v1/media/cad_1/stream',
          sourceType: AudioSourceType.online,
        ),
        accessToken: 'secret.jwt.token',
      );
      expect(
        playback.capturedHeaders.last?['Authorization'],
        'Bearer secret.jwt.token',
      );
    });

    test('cross-origin redirects never leak Authorization headers', () async {
      expect(
        StreamSecurityPolicy.shouldPreserveAuthOnRedirect(
          Uri.parse('$prodBackend/api/v1/media/art'),
          Uri.parse('https://cdn.other-host.com/art.jpg'),
          backendBaseUrl: prodBackend,
        ),
        isFalse,
      );
      expect(
        StreamSecurityPolicy.shouldPreserveAuthOnRedirect(
          Uri.parse('$prodBackend/api/v1/media/art'),
          Uri.parse('$prodBackend/api/v1/media/art-v2'),
          backendBaseUrl: prodBackend,
        ),
        isTrue,
      );

      // Real loopback redirect test with MediaArtworkCacheService across two ports (different origins).
      String? targetAuthHeader;
      final targetServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      targetServer.listen((HttpRequest req) async {
        targetAuthHeader = req.headers.value(HttpHeaders.authorizationHeader);
        req.response.statusCode = 200;
        req.response.add(<int>[0x89, 0x50, 0x4E, 0x47]);
        await req.response.close();
      });

      final redirectServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      redirectServer.listen((HttpRequest req) async {
        req.response.statusCode = HttpStatus.found;
        req.response.headers.set(
          HttpHeaders.locationHeader,
          'http://127.0.0.1:${targetServer.port}/image.png',
        );
        await req.response.close();
      });

      final tempDir = await Directory.systemTemp.createTemp('cadence_art_redirect_');
      try {
        final cache = MediaArtworkCacheService(cacheDirectory: tempDir);
        final uri = await cache.resolveArtUri(
          TrackModel(
            id: 'art_redirect_test',
            title: 'Test',
            artistId: 'a',
            artistName: 'Artist',
            audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=1',
            artworkUrl: 'http://127.0.0.1:${redirectServer.port}/redirect',
          ),
          accessToken: 'secret.jwt.token',
        );
        expect(uri, isNotNull);
        expect(targetAuthHeader, isNull);
      } finally {
        await redirectServer.close(force: true);
        await targetServer.close(force: true);
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
  });

  group('PlayerProvider — Expired Jamendo URL Recovery', () {
    const expiredTrack = TrackModel(
      id: 'jamendo_555',
      title: 'Expired Signal',
      artistId: 'art_55',
      artistName: 'Nova',
      albumTitle: 'Horizon',
      audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=555&old=1',
      durationSeconds: 200,
      sourceType: AudioSourceType.jamendo,
    );

    test('refreshes expired Jamendo URL once, preserves metadata, and retries playback', () async {
      final playback = _CapturingPlaybackService()
        ..errorForTrack = (track, attempt) {
          if (attempt == 1) {
            return const HttpException('403 Forbidden: URL expired');
          }
          return null;
        };
      final online = _StubOnlineMusicService(
        onGetTrackDetails: (id) async => const OnlineTrackModel(
          id: '555',
          name: 'Expired Signal',
          artistName: 'Nova',
          audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=555&fresh=1',
          source: 'jamendo',
        ),
      );
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        onlineMusicService: online,
      );
      addTearDown(provider.dispose);

      await provider.playTrack(expiredTrack);

      expect(online.getTrackDetailsCalls, 1);
      expect(playback.loadedTracks, hasLength(2));
      expect(
        provider.state.currentTrack?.audioUrl,
        'https://prod-1.storage.jamendo.com/?trackid=555&fresh=1',
      );
      expect(provider.state.currentTrack?.title, 'Expired Signal');
      expect(provider.state.currentTrack?.albumTitle, 'Horizon');
      expect(provider.state.status, PlaybackStatus.playing);
    });

    test('caps expired URL refresh at ONE retry to prevent infinite loops', () async {
      final playback = _CapturingPlaybackService()
        ..errorForTrack = (_, _) =>
            const HttpException('403 Forbidden: URL expired');
      final online = _StubOnlineMusicService(
        onGetTrackDetails: (id) async => const OnlineTrackModel(
          id: '555',
          name: 'Expired Signal',
          artistName: 'Nova',
          audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=555&fresh=2',
          source: 'jamendo',
        ),
      );
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        onlineMusicService: online,
      );
      addTearDown(provider.dispose);

      await provider.playTrack(expiredTrack);

      expect(online.getTrackDetailsCalls, 1);
      expect(playback.loadedTracks, hasLength(2));
      expect(provider.state.status, PlaybackStatus.error);
      expect(provider.state.errorMessage, isNotNull);
    });

    test('switching tracks during in-flight URL refresh discards stale refresh response', () async {
      final refreshCompleter = Completer<OnlineTrackModel?>();
      final playback = _CapturingPlaybackService()
        ..errorForTrack = (track, _) {
          if (track.id == 'jamendo_555') {
            return const HttpException('403 Forbidden: expired');
          }
          return null;
        };
      final online = _StubOnlineMusicService(
        onGetTrackDetails: (_) => refreshCompleter.future,
      );
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        onlineMusicService: online,
      );
      addTearDown(provider.dispose);

      final firstPlay = provider.playTrack(expiredTrack);
      await Future<void>.delayed(Duration.zero);

      const secondTrack = TrackModel(
        id: 'jamendo_777',
        title: 'New Track',
        artistId: 'art_77',
        artistName: 'Echo',
        audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=777&ok=1',
        durationSeconds: 180,
        sourceType: AudioSourceType.jamendo,
      );
      await provider.playTrack(secondTrack);

      // Now complete the stale refresh for jamendo_555.
      refreshCompleter.complete(
        const OnlineTrackModel(
          id: '555',
          name: 'Expired Signal',
          artistName: 'Nova',
          audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=555&late=1',
          source: 'jamendo',
        ),
      );
      await firstPlay;

      expect(provider.state.currentTrack?.id, 'jamendo_777');
      expect(provider.state.status, PlaybackStatus.playing);
    });
  });

  group('PlayerProvider — Network Disconnect & Reconnection Recovery', () {
    const onlineTrack = TrackModel(
      id: 'jamendo_888',
      title: 'Cloud Stream',
      artistId: 'art_88',
      artistName: 'Orbit',
      audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=888',
      durationSeconds: 240,
      sourceType: AudioSourceType.jamendo,
    );

    test('recovers online playback on connectivity restoration, avoids duplicates, and respects manual pause', () async {
      var failWithNetwork = true;
      final playback = _CapturingPlaybackService()
        ..errorForTrack = (_, _) =>
            failWithNetwork ? const SocketException('Network is unreachable') : null;
      final connectivity = ConnectivityService(lookupOverride: (_) async => true);
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        connectivityService: connectivity,
      );
      addTearDown(() async {
        provider.dispose();
        await connectivity.dispose();
      });

      // 1. Offline failure -> enters error state with pending recovery.
      connectivity.reportConnectivity(false);
      await provider.playTrack(onlineTrack);
      expect(provider.state.status, PlaybackStatus.error);
      expect(provider.state.errorMessage, contains('Connection lost'));

      // 2. Network returns -> recovers automatically once (even if signaled twice).
      failWithNetwork = false;
      connectivity.reportConnectivity(true);
      connectivity.reportConnectivity(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(provider.state.status, PlaybackStatus.playing);
      expect(playback.loadedTracks, hasLength(2));

      // 3. Manual pause while offline -> connectivity return must NOT auto-resume.
      failWithNetwork = true;
      connectivity.reportConnectivity(false);
      await provider.playTrack(onlineTrack);
      expect(provider.state.status, PlaybackStatus.error);

      await provider.pause();
      final loadsAfterPause = playback.loadedTracks.length;
      failWithNetwork = false;
      connectivity.reportConnectivity(true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(playback.loadedTracks.length, loadsAfterPause);
      expect(provider.state.status, PlaybackStatus.paused);
    });

    test('local music playback remains completely independent when offline', () async {
      final playback = _CapturingPlaybackService();
      final connectivity = ConnectivityService(lookupOverride: (_) async => false);
      final provider = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        connectivityService: connectivity,
      );
      addTearDown(() async {
        provider.dispose();
        await connectivity.dispose();
      });

      connectivity.reportConnectivity(false);
      await provider.playTrack(
        const TrackModel(
          id: 'local_1',
          title: 'Offline Song',
          artistId: 'local',
          artistName: 'Device Artist',
          audioUrl: 'content://media/external/audio/media/99',
          durationSeconds: 180,
          sourceType: AudioSourceType.local,
        ),
      );
      expect(provider.state.status, PlaybackStatus.playing);
    });
  });
}
