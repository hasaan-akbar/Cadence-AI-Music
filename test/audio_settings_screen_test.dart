import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/audio_settings/models/audio_settings_model.dart';
import 'package:cadence_ai/features/audio_settings/providers/audio_settings_provider.dart';
import 'package:cadence_ai/features/audio_settings/repositories/audio_settings_repository.dart';
import 'package:cadence_ai/features/audio_settings/screens/audio_settings_screen.dart';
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
import 'package:provider/provider.dart';

class _FakeAudioSettingsRepository extends AudioSettingsRepository {
  _FakeAudioSettingsRepository({
    AudioSettingsModel? initial,
    this.failNextSave = false,
  }) : stored = initial ?? AudioSettingsModel.defaults;

  AudioSettingsModel stored;
  bool failNextSave;
  final List<AudioSettingsModel> savedSnapshots = <AudioSettingsModel>[];

  @override
  Future<AudioSettingsModel> getSettings({String? accessToken}) async => stored;

  @override
  Future<AudioSettingsModel> updateSettings(
    AudioSettingsModel settings, {
    String? accessToken,
  }) async {
    if (failNextSave) {
      failNextSave = false;
      throw const NetworkException('Could not reach preferences server.');
    }
    stored = settings;
    savedSnapshots.add(settings);
    return settings;
  }
}

class _StubAudioSession extends AudioSessionService {
  final StreamController<void> _noisy = StreamController<void>.broadcast();
  final StreamController<AudioFocusInterruption> _interruptions =
      StreamController<AudioFocusInterruption>.broadcast();

  @override
  Stream<void> get becomingNoisyStream => _noisy.stream;

  @override
  Stream<AudioFocusInterruption> get interruptionStream =>
      _interruptions.stream;

  @override
  Future<bool> configureAudioSession() async => true;

  @override
  Future<void> deactivateAudioSession() async {}

  @override
  Future<void> dispose() async {
    await _noisy.close();
    await _interruptions.close();
  }
}

class _SpyAudioPlayer extends AudioPlayerService {
  final StreamController<Duration> _pos =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _buf =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _dur =
      StreamController<Duration>.broadcast();
  final StreamController<PlaybackStatus> _status =
      StreamController<PlaybackStatus>.broadcast();
  final StreamController<void> _done = StreamController<void>.broadcast();

  final List<double> recordedVolumes = <double>[];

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
  }) async => track.duration;

  @override
  Future<void> play() async => _status.add(PlaybackStatus.playing);

  @override
  Future<void> pause() async => _status.add(PlaybackStatus.paused);

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setVolume(double volume) async {
    recordedVolumes.add(volume);
  }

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
  final listFinder = find.byKey(const Key('audio_settings_list'));
  for (var attempt = 0; attempt < 16; attempt++) {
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
  testWidgets(
    'loads saved audio preferences, persists changes to backend, and synchronizes live with PlayerProvider',
    (tester) async {
      final repo = _FakeAudioSettingsRepository(
        initial: const AudioSettingsModel(
          streamingQuality: 'high',
          wifiStreamingQuality: 'lossless',
          downloadQuality: 'lossless',
          normalizeVolume: true,
          gaplessPlayback: true,
          crossfadeSeconds: 0,
        ),
      );
      final audioProvider = AudioSettingsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );
      final spyEngine = _SpyAudioPlayer();
      final playerProvider = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: spyEngine,
            audioSessionService: _StubAudioSession(),
          ),
        ),
        audioSettingsProvider: audioProvider,
      );

      addTearDown(() {
        playerProvider.dispose();
        audioProvider.dispose();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AudioSettingsProvider>.value(
              value: audioProvider,
            ),
            ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: AudioSettingsScreen(provider: audioProvider),
            onGenerateRoute: (settings) {
              if (settings.name == RouteNames.equalizer) {
                return MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('Equalizer View')),
                );
              }
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Default High Fidelity tier clearly labeled and synchronized.
      expect(find.text('DEFAULT'), findsOneWidget);
      expect(playerProvider.effectiveEngineVolume, closeTo(0.88, 0.001));

      // Switch Cellular streaming quality to Lossless CD Master -> shows metered notice & persists
      await _scrollTo(
        tester,
        find.byKey(const Key('cellular_quality_lossless')),
      );
      await tester.tap(find.byKey(const Key('cellular_quality_lossless')));
      await tester.pumpAndSettle();

      expect(audioProvider.settings.streamingTier, AudioQualityTier.lossless);
      expect(
        playerProvider.audioSettings.streamingTier,
        AudioQualityTier.lossless,
      );
      expect(
        find.byKey(const Key('audio_settings_cellular_data_notice')),
        findsOneWidget,
      );

      // Update Wi-Fi quality via modal bottom sheet to Hi-Res
      await _scrollTo(
        tester,
        find.byKey(const Key('audio_settings_wifi_change_button')),
      );
      await tester.tap(
        find.byKey(const Key('audio_settings_wifi_change_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wifi_quality_hires')));
      await tester.pumpAndSettle();
      expect(audioProvider.settings.wifiStreamingTier, AudioQualityTier.hires);

      // Toggle Volume Normalization OFF -> PlayerProvider immediately updates gain ceiling from 0.88 to 1.0
      await _scrollTo(
        tester,
        find.byKey(const Key('audio_settings_normalize_switch')),
      );
      await tester.tap(
        find.byKey(const Key('audio_settings_normalize_switch')),
      );
      await tester.pumpAndSettle();

      expect(audioProvider.settings.normalizeVolume, isFalse);
      expect(playerProvider.effectiveEngineVolume, closeTo(1.0, 0.001));
      expect(spyEngine.recordedVolumes, contains(closeTo(1.0, 0.001)));

      // Toggle Gapless Playback & change Buffer Profile to Low
      await _scrollTo(
        tester,
        find.byKey(const Key('audio_settings_gapless_switch')),
      );
      await tester.tap(find.byKey(const Key('audio_settings_gapless_switch')));
      await tester.pumpAndSettle();
      expect(playerProvider.audioSettings.gaplessPlayback, isFalse);

      await _scrollTo(
        tester,
        find.byKey(const Key('audio_settings_buffer_low')),
      );
      await tester.tap(find.byKey(const Key('audio_settings_buffer_low')));
      await tester.pumpAndSettle();
      expect(
        audioProvider.settings.resolvedBufferProfile,
        AudioBufferProfile.low,
      );

      // Reset to defaults via top bar reset button + confirmation dialog
      await tester.tap(find.byKey(const Key('audio_settings_reset_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('audio_settings_reset_confirm')));
      await tester.pumpAndSettle();

      expect(audioProvider.settings, AudioSettingsModel.defaults);
      expect(playerProvider.effectiveEngineVolume, closeTo(0.88, 0.001));
      expect(repo.savedSnapshots, isNotEmpty);
    },
  );

  testWidgets('displays error banner on failed sync and recovers on Retry', (
    tester,
  ) async {
    final repo = _FakeAudioSettingsRepository(failNextSave: true);
    final provider = AudioSettingsProvider(
      repository: repo,
      readAccessToken: () async => 'valid-jwt',
    );
    addTearDown(provider.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AudioSettingsProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: AudioSettingsScreen(provider: provider),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.byKey(const Key('cellular_quality_standard')));
    await tester.tap(find.byKey(const Key('cellular_quality_standard')));
    await tester.pumpAndSettle();

    // Scroll back to top to inspect error banner & retry
    await tester.drag(
      find.byKey(const Key('audio_settings_list')),
      const Offset(0, 900),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('audio_settings_error_banner')),
      findsOneWidget,
    );
    expect(find.text('Could not reach preferences server.'), findsOneWidget);

    await tester.tap(find.byKey(const Key('audio_settings_retry_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('audio_settings_error_banner')), findsNothing);
    expect(provider.isSyncedWithAccount, isTrue);
    expect(repo.stored.streamingTier, AudioQualityTier.standard);
  });
}
