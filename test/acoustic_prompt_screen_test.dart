import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_studio/models/studio_settings_model.dart';
import 'package:cadence_ai/features/ai_studio/providers/studio_provider.dart';
import 'package:cadence_ai/features/ai_studio/repositories/studio_repository.dart';
import 'package:cadence_ai/features/ai_studio/screens/acoustic_prompt_screen.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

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

class _StubAudioPlayer extends AudioPlayerService {
  final StreamController<Duration> _pos =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _buf =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _dur =
      StreamController<Duration>.broadcast();
  final StreamController<PlaybackStatus> _status =
      StreamController<PlaybackStatus>.broadcast();
  final StreamController<void> _done = StreamController<void>.broadcast();

  final List<String> playedUrls = <String>[];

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
    playedUrls.add(track.audioUrl);
    _dur.add(track.duration);
    return track.duration;
  }

  @override
  Future<void> play() async => _status.add(PlaybackStatus.playing);

  @override
  Future<void> pause() async => _status.add(PlaybackStatus.paused);

  @override
  Future<void> seek(Duration position) async => _pos.add(position);

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setLoopMode(PlayerRepeatMode mode) async {}

  @override
  Future<void> stop() async => _status.add(PlaybackStatus.idle);

  @override
  Future<void> dispose() async {
    await _pos.close();
    await _buf.close();
    await _dur.close();
    await _status.close();
    await _done.close();
  }
}

class _FakeAcousticRepository extends StudioRepository {
  _FakeAcousticRepository();

  bool audioEngineConfigured = false;
  StudioSettingsModel? lastSubmitted;
  int synthesizeCalls = 0;

  static const TrackModel inspirationTrack = TrackModel(
    id: 'trk_insp_1',
    title: 'Hyperborea - Continuous Wave',
    artistId: 'art_solar',
    artistName: 'Solar Fields',
    audioUrl: 'https://cdn.cadence.local/hyperborea.mp3',
    durationSeconds: 260,
  );

  @override
  Future<StudioOverviewPayload> fetchOverview({String? accessToken}) async {
    return StudioOverviewPayload(
      isAuthenticated: accessToken != null,
      capabilities: StudioCapabilitiesModel(
        audioSynthesisAvailable: audioEngineConfigured,
        stemIsolationAvailable: audioEngineConfigured,
        provider: audioEngineConfigured ? 'python_agent' : 'unconfigured',
        modelVersion: audioEngineConfigured ? 'cadence-audio-v1' : 'none',
      ),
      hiddenGem: inspirationTrack,
    );
  }

  @override
  Future<StudioTaskModel> runSynthesis(
    StudioSettingsModel settings, {
    String? accessToken,
    String? idempotencyKey,
  }) async {
    synthesizeCalls++;
    lastSubmitted = settings;
    if (!audioEngineConfigured) {
      throw const NetworkException(
        'Audio synthesis backend is not configured on this server.',
        statusCode: 503,
      );
    }
    return StudioTaskModel(
      id: 'stu_acoustic_1',
      taskType: 'studio_synthesis',
      status: 'completed',
      title: 'Nocturnal Focus Calibration',
      prompt: settings.prompt,
      moods: settings.selectedMoods,
      bpm: settings.bpm,
      musicalKey: settings.musicalKey,
      durationSeconds: settings.durationSeconds,
      audioUrl: '/api/v1/media/med_acoustic_1/stream',
      provider: 'python_agent',
      modelVersion: 'cadence-audio-v1',
    );
  }
}

void main() {
  late _StubAudioPlayer stubAudioPlayer;
  late _StubAudioSession stubAudioSession;
  late QueueProvider queueProvider;
  late PlayerProvider playerProvider;
  late _FakeAcousticRepository fakeRepository;

  setUp(() {
    stubAudioPlayer = _StubAudioPlayer();
    stubAudioSession = _StubAudioSession();
    queueProvider = QueueProvider();
    playerProvider = PlayerProvider(
      repository: PlayerRepository(
        playbackService: PlaybackService(
          audioPlayerService: stubAudioPlayer,
          audioSessionService: stubAudioSession,
        ),
      ),
      queueProvider: queueProvider,
    );
    fakeRepository = _FakeAcousticRepository();
  });

  tearDown(() {
    playerProvider.dispose();
  });

  Widget buildApp(StudioProvider studioProvider) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
        ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
        ChangeNotifierProvider<StudioProvider>.value(value: studioProvider),
      ],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: AcousticPromptScreen(provider: studioProvider),
      ),
    );
  }

  testWidgets(
    'validates empty prompt, auto-fills from calibration, and surfaces 503 error honestly',
    (tester) async {
      fakeRepository.audioEngineConfigured = false;
      final studioProvider = StudioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(studioProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(buildApp(studioProvider));
      await tester.pumpAndSettle();

      expect(find.text('Sonic Valence Calibration'), findsOneWidget);
      expect(find.text('AUDIO ENGINE OFFLINE'), findsOneWidget);

      // Empty prompt fails validation locally.
      await tester.tap(find.byKey(const Key('acoustic_apply_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('acoustic_prompt_error')), findsOneWidget);
      expect(fakeRepository.synthesizeCalls, 0);

      // Auto-fill prompt from current calibration and submit against unconfigured backend.
      await tester.tap(
        find.byKey(const Key('acoustic_autofill_prompt_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('acoustic_apply_button')));
      await tester.pumpAndSettle();

      expect(fakeRepository.synthesizeCalls, 1);
      expect(studioProvider.actionErrorMessage, contains('not configured'));
      expect(studioProvider.successMessage, isNull);
    },
  );

  testWidgets(
    'updates acoustic calibration controls, resets cleanly, and submits configured synthesis with playback',
    (tester) async {
      fakeRepository.audioEngineConfigured = true;
      final studioProvider = StudioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(studioProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(buildApp(studioProvider));
      await tester.pumpAndSettle();

      expect(find.text('ACOUSTIC ENGINE READY'), findsOneWidget);

      // Scroll to Mood nodes and toggle Dark Synth.
      await tester.drag(
        find.byKey(const Key('acoustic_prompt_scroll_view')),
        const Offset(0, -520),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('acoustic_mood_Dark Synth')));
      await tester.pumpAndSettle();
      expect(studioProvider.settings.selectedMoods, contains('Dark Synth'));

      // Scroll to Spatial Stage & Atmosphere controls and change them.
      await tester.drag(
        find.byKey(const Key('acoustic_prompt_scroll_view')),
        const Offset(0, -680),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('acoustic_spatial_nearfield')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('acoustic_space_drum_room')));
      await tester.pumpAndSettle();

      expect(studioProvider.settings.spatialStage, 'nearfield_studio');
      expect(studioProvider.settings.atmosphereSpace, 'punchy_drum_room');

      // Reset restores defaults.
      await tester.tap(find.byKey(const Key('acoustic_reset_button')));
      await tester.pumpAndSettle();
      expect(studioProvider.settings.spatialStage, 'binaural_3d');
      expect(studioProvider.settings.atmosphereSpace, 'ethereal_cathedral');

      // Re-apply nearfield + custom prompt and submit synthesis.
      studioProvider.updateSpatialStage('nearfield_studio');
      studioProvider.updateListeningContext('Midnight Sprint');
      await tester.drag(
        find.byKey(const Key('acoustic_prompt_scroll_view')),
        const Offset(0, 1200),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('acoustic_prompt_input')),
        'Warm analog midnight synth drive with tight drums',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('acoustic_apply_button')));
      await tester.pumpAndSettle();

      expect(fakeRepository.synthesizeCalls, 1);
      expect(fakeRepository.lastSubmitted?.spatialStage, 'nearfield_studio');
      expect(fakeRepository.lastSubmitted?.listeningContext, 'Midnight Sprint');
      expect(studioProvider.lastTask?.title, 'Nocturnal Focus Calibration');

      // Scroll down to play the synthesized result via shared PlayerProvider.
      await tester.drag(
        find.byKey(const Key('acoustic_prompt_scroll_view')),
        const Offset(0, -1450),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('acoustic_result_play_stu_acoustic_1')),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(
        stubAudioPlayer.playedUrls.first,
        endsWith('/api/v1/media/med_acoustic_1/stream'),
      );
      expect(
        playerProvider.state.currentTrack?.title,
        'Nocturnal Focus Calibration',
      );
    },
  );
}
