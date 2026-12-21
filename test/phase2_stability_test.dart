import 'dart:async';
import 'dart:io';

import 'package:cadence_ai/core/config/app_environment.dart';
import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/home/providers/home_provider.dart';
import 'package:cadence_ai/features/home/repositories/home_repository.dart';
import 'package:cadence_ai/features/home/services/home_service.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter_test/flutter_test.dart';

class _TrackingAudioPlayerService extends AudioPlayerService {
  int playCalls = 0;
  int pauseCalls = 0;
  final List<double> volumes = <double>[];

  @override
  Future<Duration?> loadTrack(
    TrackModel track, {
    Map<String, String>? headers,
  }) async => track.duration;

  @override
  Future<void> play() async {
    playCalls++;
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
  }

  @override
  Future<void> setVolume(double volume) async {
    volumes.add(volume);
  }

  @override
  Future<void> setLoopMode(PlayerRepeatMode mode) async {}

  @override
  Future<void> stop() async {}
}

class _ControllableAudioSessionService extends AudioSessionService {
  final StreamController<AudioFocusInterruption> interruptions =
      StreamController<AudioFocusInterruption>.broadcast();
  final StreamController<void> noisy = StreamController<void>.broadcast();

  @override
  Stream<AudioFocusInterruption> get interruptionStream => interruptions.stream;

  @override
  Stream<void> get becomingNoisyStream => noisy.stream;

  @override
  Future<bool> configureAudioSession() async => true;

  @override
  Future<void> deactivateAudioSession() async {}

  @override
  Future<void> dispose() async {
    await interruptions.close();
    await noisy.close();
    await super.dispose();
  }
}

class _DelayedHomeService extends HomeService {
  final Completer<Map<String, dynamic>> completer =
      Completer<Map<String, dynamic>>();

  @override
  Future<Map<String, dynamic>> fetchHomeFeed({
    String? category,
    String? accessToken,
  }) => completer.future;
}

void main() {
  group('ApiClient HTTP status & malformed response handling', () {
    late HttpServer server;
    late ApiClient client;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest req) async {
        final path = req.uri.path;
        if (path == '/empty-200') {
          req.response.statusCode = 200;
        } else if (path == '/bad-json') {
          req.response.statusCode = 200;
          req.response.write('{not valid json');
        } else if (path.startsWith('/status/')) {
          final code = int.parse(path.substring('/status/'.length));
          req.response.statusCode = code;
          req.response.write('plain non-json body');
        }
        await req.response.close();
      });
      client = ApiClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        environment: AppEnvironment.development,
      );
    });

    tearDown(() async {
      client.close(force: true);
      await server.close(force: true);
    });

    test('handles empty 200 and invalid JSON 200 cleanly', () async {
      final empty = await client.get('/empty-200');
      expect(empty, isEmpty);

      await expectLater(
        client.get('/bad-json'),
        throwsA(
          isA<NetworkException>().having(
            (e) => e.code,
            'code',
            'invalid_response_format',
          ),
        ),
      );
    });

    test('maps 400, 401, 403, 404, 409, 422, 429, and 500 to consistent user-safe codes', () async {
      final expected = <int, String>{
        400: 'bad_request',
        401: 'unauthorized',
        403: 'forbidden',
        404: 'not_found',
        409: 'conflict',
        422: 'validation_error',
        429: 'rate_limited',
        500: 'internal_server_error',
      };
      for (final entry in expected.entries) {
        await expectLater(
          client.post('/status/${entry.key}'),
          throwsA(
            isA<NetworkException>()
                .having((e) => e.statusCode, 'statusCode', entry.key)
                .having((e) => e.code, 'code', entry.value),
          ),
        );
      }
    });
  });

  group('PlaybackService audio focus & interruption reliability', () {
    const sampleTrack = TrackModel(
      id: 'trk_1',
      title: 'Nocturne',
      artistId: 'art_1',
      artistName: 'Cadence',
      audioUrl: 'https://example.com/audio.mp3',
      durationSeconds: 180,
    );

    test('resumes after transient pause only if playback was active, and never resumes after permanentPause', () async {
      final player = _TrackingAudioPlayerService();
      final session = _ControllableAudioSessionService();
      final service = PlaybackService(
        audioPlayerService: player,
        audioSessionService: session,
      );
      addTearDown(service.dispose);

      // 1. Start playing -> transient pause (e.g. phone call) -> resume resumes playback.
      await service.loadAndPlay(
        sampleTrack,
        volume: 0.8,
        repeatMode: PlayerRepeatMode.off,
      );
      expect(player.playCalls, 1);

      session.interruptions.add(AudioFocusInterruption.pause);
      await Future<void>.delayed(Duration.zero);
      expect(player.pauseCalls, 1);

      session.interruptions.add(AudioFocusInterruption.resume);
      await Future<void>.delayed(Duration.zero);
      expect(player.playCalls, 2);

      // 2. User manually pauses -> incoming phone call -> call ends must NOT auto-resume.
      await service.pause();
      final playsBeforeCall = player.playCalls;
      session.interruptions.add(AudioFocusInterruption.pause);
      await Future<void>.delayed(Duration.zero);
      session.interruptions.add(AudioFocusInterruption.resume);
      await Future<void>.delayed(Duration.zero);
      expect(player.playCalls, playsBeforeCall);

      // 3. Resume playing -> permanent focus loss (another media app) -> must NOT auto-resume.
      await service.resume();
      final playsBeforePermanentLoss = player.playCalls;
      session.interruptions.add(AudioFocusInterruption.permanentPause);
      await Future<void>.delayed(Duration.zero);
      session.interruptions.add(AudioFocusInterruption.resume);
      await Future<void>.delayed(Duration.zero);
      expect(player.playCalls, playsBeforePermanentLoss);

      // 4. Ducking lowers volume and restores exact prior volume on resume.
      session.interruptions.add(AudioFocusInterruption.duck);
      await Future<void>.delayed(Duration.zero);
      expect(player.volumes.last, closeTo(0.2, 0.001));
      session.interruptions.add(AudioFocusInterruption.resume);
      await Future<void>.delayed(Duration.zero);
      expect(player.volumes.last, closeTo(0.8, 0.001));
    });
  });

  group('Provider lifecycle safety', () {
    test('HomeProvider does not throw if disposed while fetch is in-flight', () async {
      final delayedService = _DelayedHomeService();
      final provider = HomeProvider(
        repository: HomeRepository(service: delayedService),
      );
      final future = provider.loadHomeFeed();
      provider.dispose();
      delayedService.completer.complete(<String, dynamic>{
        'success': true,
        'data': <String, dynamic>{},
      });
      await future;
    });
  });
}
