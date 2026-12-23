import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_studio/models/studio_settings_model.dart';
import 'package:cadence_ai/features/ai_studio/providers/studio_provider.dart';
import 'package:cadence_ai/features/ai_studio/repositories/studio_repository.dart';
import 'package:cadence_ai/features/ai_studio/screens/ai_studio_screen.dart';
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

  final List<String> playedTrackIds = <String>[];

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
    playedTrackIds.add(track.id);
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

class _FakeStudioRepository extends StudioRepository {
  _FakeStudioRepository();

  bool failOverview = false;
  bool audioEngineConfigured = false;
  StudioSettingsModel? lastSubmittedSettings;
  int synthesizeCalls = 0;

  static const TrackModel hiddenGem = TrackModel(
    id: 'trk_gem_1',
    title: 'Quantum Horizon',
    artistId: 'art_sora',
    artistName: 'Sora Vance',
    albumTitle: 'Ambient Skies',
    audioUrl: 'https://cdn.cadence.local/quantum-horizon.mp3',
    durationSeconds: 210,
  );

  static const StudioTaskModel existingTask = StudioTaskModel(
    id: 'stu_existing_1',
    taskType: 'studio_synthesis',
    status: 'completed',
    title: 'Rainy Neon Drift',
    prompt: 'brooding cyberpunk night drive with heavy 808s',
    moods: <String>['Dark Synth'],
    bpm: 124,
    musicalKey: 'A Minor',
    durationSeconds: 60,
    audioUrl: 'https://cdn.cadence.local/studio/rainy-neon-drift.mp3',
    provider: 'python_agent',
    modelVersion: 'cadence-audio-v1',
  );

  @override
  Future<StudioOverviewPayload> fetchOverview({String? accessToken}) async {
    if (failOverview) {
      failOverview = false;
      throw const NetworkException('Studio backend temporarily unreachable.');
    }
    return StudioOverviewPayload(
      isAuthenticated: accessToken != null,
      capabilities: StudioCapabilitiesModel(
        audioSynthesisAvailable: audioEngineConfigured,
        stemIsolationAvailable: audioEngineConfigured,
        provider: audioEngineConfigured ? 'python_agent' : 'unconfigured',
        modelVersion: audioEngineConfigured ? 'cadence-audio-v1' : 'none',
        statusMessage: audioEngineConfigured
            ? 'Connected to python_agent (cadence-audio-v1).'
            : 'Audio synthesis engine is not configured on this server.',
      ),
      tasteProfile: const StudioTasteProfileModel(
        hasProfileData: true,
        sampleCount: 14,
        melodicDensity: 84,
        electronicResonance: 76,
        harmonicComplexity: 62,
        topGenres: <String>['Synthwave', 'Ambient'],
      ),
      hiddenGem: hiddenGem,
      recentTasks: const <StudioTaskModel>[existingTask],
    );
  }

  @override
  Future<StudioTaskModel> runSynthesis(
    StudioSettingsModel settings, {
    String? accessToken,
    String? idempotencyKey,
  }) async {
    synthesizeCalls++;
    lastSubmittedSettings = settings;
    if (!audioEngineConfigured) {
      throw const NetworkException(
        'Audio synthesis backend is not configured on this server.',
        statusCode: 503,
      );
    }
    return StudioTaskModel(
      id: 'stu_new_1',
      taskType: 'studio_synthesis',
      status: 'completed',
      title: 'Midnight Synth Flow',
      prompt: settings.prompt,
      moods: settings.selectedMoods,
      bpm: settings.bpm,
      musicalKey: settings.musicalKey,
      durationSeconds: settings.durationSeconds,
      audioUrl: 'https://cdn.cadence.local/studio/midnight-synth-flow.mp3',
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
  late _FakeStudioRepository fakeRepository;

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
    fakeRepository = _FakeStudioRepository();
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
        home: AiStudioScreen(provider: studioProvider),
      ),
    );
  }

  testWidgets(
    'displays studio prompt composer, mood matrix, parameters, taste radar, hidden gem, and recent syntheses',
    (tester) async {
      final studioProvider = StudioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(studioProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(buildApp(studioProvider));
      await tester.pumpAndSettle();

      expect(find.text('Cadence AI Studio'), findsOneWidget);
      expect(find.text('Audio Engine Offline'), findsOneWidget);
      expect(
        find.byKey(const Key('studio_unconfigured_notice')),
        findsOneWidget,
      );

      // Scroll through Mood Matrix, Parameters, Taste Radar, and Recent Syntheses.
      await tester.drag(
        find.byKey(const Key('ai_studio_scroll_view')),
        const Offset(0, -450),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mood & Energy Matrix'), findsOneWidget);

      await tester.drag(
        find.byKey(const Key('ai_studio_scroll_view')),
        const Offset(0, -580),
      );
      await tester.pumpAndSettle();
      expect(find.text('Synthesis Parameters'), findsOneWidget);

      await tester.drag(
        find.byKey(const Key('ai_studio_scroll_view')),
        const Offset(0, -560),
      );
      await tester.pumpAndSettle();
      expect(find.text('Acoustic Taste Radar'), findsOneWidget);
      expect(find.text('Quantum Horizon'), findsOneWidget);

      await tester.drag(
        find.byKey(const Key('ai_studio_scroll_view')),
        const Offset(0, -450),
      );
      await tester.pumpAndSettle();
      expect(find.text('Recent Syntheses'), findsOneWidget);
      expect(find.text('Rainy Neon Drift'), findsOneWidget);
    },
  );

  testWidgets(
    'validates empty prompt and surfaces real backend 503 error without simulating success',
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

      // Empty prompt fails local validation cleanly.
      await tester.drag(
        find.byKey(const Key('ai_studio_scroll_view')),
        const Offset(0, -140),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('studio_generate_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('studio_prompt_error')), findsOneWidget);
      expect(fakeRepository.synthesizeCalls, 0);

      // Enter valid prompt and submit against unconfigured backend.
      await tester.enterText(
        find.byKey(const Key('studio_prompt_input')),
        'Rainy neon cyberpunk synthwave drive',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('studio_generate_button')));
      await tester.pumpAndSettle();

      expect(fakeRepository.synthesizeCalls, 1);
      expect(studioProvider.actionErrorMessage, contains('not configured'));
      expect(studioProvider.successMessage, isNull);
    },
  );

  testWidgets(
    'submits real synthesis parameters when audio backend is configured and allows playback & remix',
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

      expect(find.text('Engine Ready'), findsOneWidget);

      // Tap first inspiration chip to populate prompt, mood, and BPM.
      await tester.drag(
        find.byKey(const Key('ai_studio_scroll_view')),
        const Offset(0, -220),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('studio_inspiration_0')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('studio_generate_button')));
      await tester.pumpAndSettle();

      expect(fakeRepository.synthesizeCalls, 1);
      expect(fakeRepository.lastSubmittedSettings?.bpm, 118);
      expect(
        fakeRepository.lastSubmittedSettings?.selectedMoods,
        contains('Dark Synth'),
      );
      expect(studioProvider.recentTasks.first.title, 'Midnight Synth Flow');

      // Scroll down to recent syntheses and play the newly synthesized audio.
      await tester.drag(
        find.byKey(const Key('ai_studio_scroll_view')),
        const Offset(0, -1650),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('studio_task_play_stu_new_1')));
      await tester.pump(const Duration(milliseconds: 120));
      expect(stubAudioPlayer.playedTrackIds, contains('stu_new_1'));
      expect(playerProvider.state.currentTrack?.title, 'Midnight Synth Flow');
    },
  );

  testWidgets('displays error state with Retry and recovers on retry', (
    tester,
  ) async {
    fakeRepository.failOverview = true;
    final studioProvider = StudioProvider(
      repository: fakeRepository,
      readAccessToken: () async => 'test-token',
    );
    addTearDown(studioProvider.dispose);

    await tester.pumpWidget(buildApp(studioProvider));
    await tester.pumpAndSettle();

    expect(
      find.text('Studio backend temporarily unreachable.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('studio_prompt_input')), findsOneWidget);
  });
}
