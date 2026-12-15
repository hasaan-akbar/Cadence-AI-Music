import 'dart:async';

import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/core/utils/logger.dart';
import 'package:cadence_ai/features/audio_settings/models/audio_settings_model.dart';
import 'package:cadence_ai/features/audio_settings/providers/audio_settings_provider.dart';
import 'package:cadence_ai/features/audio_settings/repositories/audio_settings_repository.dart';
import 'package:cadence_ai/features/audio_settings/screens/playback_diagnostics_screen.dart';
import 'package:cadence_ai/features/audio_settings/services/playback_diagnostics_service.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAudioSettingsRepo extends AudioSettingsRepository {
  AudioSettingsModel stored = const AudioSettingsModel(
    streamingQuality: 'hires',
    normalizeVolume: true,
  );

  @override
  Future<AudioSettingsModel> getSettings({String? accessToken}) async => stored;

  @override
  Future<AudioSettingsModel> updateSettings(
    AudioSettingsModel settings, {
    String? accessToken,
  }) async {
    stored = settings;
    return settings;
  }
}

class _FakeDiagnosticsService extends PlaybackDiagnosticsService {
  _FakeDiagnosticsService({required this.snapshot});

  BackendHealthSnapshot snapshot;
  int checkCount = 0;

  @override
  Future<BackendHealthSnapshot> checkBackendHealth() async {
    checkCount++;
    return snapshot;
  }
}

class _StubAudioSession extends AudioSessionService {
  final StreamController<void> _noisy = StreamController<void>.broadcast();
  final StreamController<AudioFocusInterruption> _interruptions =
      StreamController<AudioFocusInterruption>.broadcast();

  int configureCount = 0;

  @override
  Stream<void> get becomingNoisyStream => _noisy.stream;

  @override
  Stream<AudioFocusInterruption> get interruptionStream =>
      _interruptions.stream;

  @override
  bool get isConfigured => configureCount > 0;

  @override
  Future<bool> configureAudioSession() async {
    configureCount++;
    return true;
  }

  @override
  Future<void> deactivateAudioSession() async {}

  @override
  Future<void> dispose() async {
    await _noisy.close();
    await _interruptions.close();
  }
}

class _FailingThenWorkingAudioPlayer extends AudioPlayerService {
  _FailingThenWorkingAudioPlayer({this.failNextLoad = false});

  bool failNextLoad;
  int loadCalls = 0;

  final StreamController<Duration> _pos =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _buf =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _dur =
      StreamController<Duration>.broadcast();
  final StreamController<PlaybackStatus> _status =
      StreamController<PlaybackStatus>.broadcast();
  final StreamController<void> _done = StreamController<void>.broadcast();

  @override
  Stream<Duration> get positionStream => _pos.stream;

  @override
  Stream<Duration> get bufferedPositionStream => _buf.stream;

  @override
  Stream<Duration> get durationStream => _dur.stream;

  @override
  Stream<PlaybackStatus> get statusStream => _status.stream;

  @override
  Stream<void> get completedStream => _done.stream;

  @override
  Future<Duration?> loadTrack(
    TrackModel track, {
    Map<String, String>? headers,
  }) async {
    loadCalls++;
    if (failNextLoad) {
      failNextLoad = false;
      throw const FormatException('Stream decode timeout');
    }
    return track.duration;
  }

  @override
  Future<void> play() async => _status.add(PlaybackStatus.playing);

  @override
  Future<void> pause() async => _status.add(PlaybackStatus.paused);

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setLoopMode(PlayerRepeatMode mode) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _pos.close();
    await _buf.close();
    await _dur.close();
    await _status.close();
    await _done.close();
  }
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  final listFinder = find.byKey(const Key('diagnostics_scroll_view'));
  for (var attempt = 0; attempt < 14; attempt++) {
    if (target.evaluate().isNotEmpty) {
      final dy = tester.getCenter(target).dy;
      if (dy >= 76 && dy <= 520) return;
      await tester.drag(listFinder, Offset(0, dy > 520 ? -220 : 220));
      await tester.pumpAndSettle();
    } else {
      await tester.drag(listFinder, const Offset(0, -240));
      await tester.pumpAndSettle();
    }
  }
}

void main() {
  setUp(AppLogger.clearBuffer);

  test('AppLogger strictly redacts Bearer tokens, JWTs, passwords, emails, and MongoDB URIs', () {
    AppLogger.warning(
      'Auth header Bearer super.secret.token123 failed for alice@cadence.ai '
      'with jwt eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1c3JfMSJ9.abc12345678 '
      'password=MyPassword99 mongodb+srv://admin:pass@cluster0.test/cadence '
      'https://cdn.cadence.ai/stream?token=xyz987',
      tag: 'SecurityTest',
    );

    final exported = AppLogger.exportSanitizedLog();
    expect(exported, isNot(contains('super.secret.token123')));
    expect(exported, isNot(contains('alice@cadence.ai')));
    expect(exported, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
    expect(exported, isNot(contains('MyPassword99')));
    expect(exported, isNot(contains('admin:pass')));
    expect(exported, isNot(contains('xyz987')));
    expect(exported, contains('[REDACTED]'));
    expect(exported, contains('[REDACTED_JWT]'));
    expect(exported, contains('[REDACTED_EMAIL]'));
  });

  testWidgets(
    'surfaces real playback error, re-initializes session to recover, switches to 320kbps fallback, and exports redacted report',
    (tester) async {
      final audioRepo = _FakeAudioSettingsRepo();
      final audioProvider = AudioSettingsProvider(
        repository: audioRepo,
        readAccessToken: () async => 'secret-jwt-token-must-not-leak',
      );
      await audioProvider.load();

      final stubSession = _StubAudioSession();
      final engine = _FailingThenWorkingAudioPlayer(failNextLoad: true);
      final playerProvider = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: engine,
            audioSessionService: stubSession,
          ),
        ),
        audioSettingsProvider: audioProvider,
      );

      // Trigger a real playback error so diagnostics displays actual error state.
      await playerProvider.playTrack(
        const TrackModel(
          id: 'trk_diag_1',
          title: 'Resonance Test',
          artistId: 'art_1',
          artistName: 'Cadence Ensemble',
          audioUrl: 'https://cdn.cadence.local/test.flac',
          durationSeconds: 200,
        ),
      );
      expect(playerProvider.state.status, PlaybackStatus.error);

      final diagService = _FakeDiagnosticsService(
        snapshot: BackendHealthSnapshot(
          isReachable: true,
          status: 'ok',
          checkedAt: DateTime.now().toUtc(),
          latencyMs: 18,
          databaseHealthy: true,
        ),
      );

      String? copiedReport;
      addTearDown(() {
        playerProvider.dispose();
        audioProvider.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: PlaybackDiagnosticsScreen(
            diagnosticsService: diagService,
            playerProvider: playerProvider,
            audioSettingsProvider: audioProvider,
            onCopyOverride: (text) async => copiedReport = text,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Error banner & real API latency are visible.
      expect(find.text('PLAYBACK_STREAM_ERROR'), findsOneWidget);
      expect(find.text('18ms'), findsOneWidget);
      expect(find.text('ISSUE'), findsOneWidget);

      // Re-initialize Audio Session & Retry -> retries failed track and recovers!
      await _scrollTo(
        tester,
        find.byKey(const Key('diagnostics_reinitialize_button')),
      );
      await tester.tap(
        find.byKey(const Key('diagnostics_reinitialize_button')),
      );
      await tester.pumpAndSettle();

      expect(playerProvider.state.status, PlaybackStatus.playing);
      expect(stubSession.configureCount, greaterThanOrEqualTo(2));
      expect(diagService.checkCount, greaterThanOrEqualTo(2));

      // Switch to 320 kbps High Fidelity fallback -> updates AudioSettingsProvider
      await _scrollTo(
        tester,
        find.byKey(const Key('diagnostics_fallback_quality_button')),
      );
      await tester.tap(
        find.byKey(const Key('diagnostics_fallback_quality_button')),
      );
      await tester.pumpAndSettle();
      expect(audioProvider.settings.streamingTier, AudioQualityTier.high);

      // Copy sanitized diagnostic report -> verifies real telemetry & zero token leak
      await _scrollTo(
        tester,
        find.byKey(const Key('diagnostics_copy_log_button')),
      );
      await tester.tap(find.byKey(const Key('diagnostics_copy_log_button')));
      await tester.pumpAndSettle();

      expect(copiedReport, isNotNull);
      expect(copiedReport, contains('Playback Status: playing'));
      expect(copiedReport, contains('Streaming Quality (Cellular): high'));
      expect(copiedReport, isNot(contains('secret-jwt-token-must-not-leak')));

      // Advance past the 2-second "Copied!" reset timer cleanly before teardown
      await tester.pump(const Duration(seconds: 3));
    },
  );
}
