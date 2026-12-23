import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_studio/models/studio_settings_model.dart';
import 'package:cadence_ai/features/ai_studio/providers/studio_provider.dart';
import 'package:cadence_ai/features/ai_studio/repositories/studio_repository.dart';
import 'package:cadence_ai/features/ai_studio/screens/stem_isolation_screen.dart';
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

class _FakeStemRepository extends StudioRepository {
  _FakeStemRepository();

  bool stemEngineConfigured = true;
  bool returnQueuedFirst = true;
  String? lastTrackId;
  String? lastPrompt;
  List<String>? lastSelectedStems;
  bool cancelledCalled = false;

  static const TrackModel sourceTrack = TrackModel(
    id: 'trk_source_1',
    title: 'Hyperfocus Pulse 04',
    artistId: 'art_kaelen',
    artistName: 'Kaelen Vance',
    audioUrl: 'https://cdn.cadence.local/hyperfocus-pulse.mp3',
    durationSeconds: 225,
  );

  @override
  Future<StudioOverviewPayload> fetchOverview({String? accessToken}) async {
    return StudioOverviewPayload(
      isAuthenticated: accessToken != null,
      capabilities: StudioCapabilitiesModel(
        audioSynthesisAvailable: stemEngineConfigured,
        stemIsolationAvailable: stemEngineConfigured,
        provider: stemEngineConfigured ? 'python_agent' : 'unconfigured',
        modelVersion: stemEngineConfigured ? 'cadence-stems-v1' : 'none',
        statusMessage: stemEngineConfigured
            ? 'Connected to python_agent.'
            : 'Stem isolation engine is not configured on this server.',
      ),
      availableTracks: const <TrackModel>[sourceTrack],
      recentTasks: const <StudioTaskModel>[],
    );
  }

  @override
  Future<StudioTaskModel> separateStems(
    String? trackId, {
    String? prompt,
    StudioSettingsModel? settings,
    String? accessToken,
    String? idempotencyKey,
  }) async {
    lastTrackId = trackId;
    lastPrompt = prompt;
    lastSelectedStems = settings?.selectedStems;

    if (!stemEngineConfigured) {
      throw const NetworkException(
        'Stem isolation backend is not configured on this server.',
        statusCode: 503,
      );
    }

    return StudioTaskModel(
      id: 'stu_stem_job_1',
      taskType: 'stem_isolation',
      status: returnQueuedFirst ? 'queued' : 'completed',
      title: trackId != null ? 'Hyperfocus Pulse 04 (Stems)' : 'Prompt Stems',
      prompt: prompt ?? 'Stem isolation: Hyperfocus Pulse 04',
      selectedStems:
          settings?.selectedStems ?? const <String>['vocals', 'drums'],
      sourceTrackId: trackId,
      bpm: settings?.bpm ?? 120,
      musicalKey: settings?.musicalKey ?? 'C Minor',
      stems: returnQueuedFirst
          ? const <String, String>{}
          : const <String, String>{
              'vocals': '/api/v1/media/med_vocals_1/stream',
              'drums': '/api/v1/media/med_drums_1/stream',
            },
      provider: 'python_agent',
      modelVersion: 'cadence-stems-v1',
    );
  }

  @override
  Future<StudioTaskModel> fetchTask({
    required String taskId,
    required String accessToken,
  }) async {
    return const StudioTaskModel(
      id: 'stu_stem_job_1',
      taskType: 'stem_isolation',
      status: 'completed',
      title: 'Hyperfocus Pulse 04 (Stems)',
      prompt: 'Stem isolation: Hyperfocus Pulse 04',
      selectedStems: <String>['vocals', 'drums', 'bass'],
      bpm: 120,
      musicalKey: 'C Minor',
      stems: <String, String>{
        'vocals': '/api/v1/media/med_vocals_1/stream',
        'drums': '/api/v1/media/med_drums_1/stream',
      },
      stemMediaIds: <String, String>{
        'vocals': 'med_vocals_1',
        'drums': 'med_drums_1',
      },
      provider: 'python_agent',
      modelVersion: 'cadence-stems-v1',
    );
  }

  @override
  Future<StudioTaskModel> cancelTask({
    required String taskId,
    required String accessToken,
  }) async {
    cancelledCalled = true;
    return const StudioTaskModel(
      id: 'stu_stem_job_1',
      taskType: 'stem_isolation',
      status: 'cancelled',
      title: 'Hyperfocus Pulse 04 (Stems)',
      prompt: 'Stem isolation: Hyperfocus Pulse 04',
      provider: 'python_agent',
      modelVersion: 'cadence-stems-v1',
    );
  }
}

void main() {
  late _StubAudioPlayer stubAudioPlayer;
  late _StubAudioSession stubAudioSession;
  late QueueProvider queueProvider;
  late PlayerProvider playerProvider;
  late _FakeStemRepository fakeRepository;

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
    fakeRepository = _FakeStemRepository();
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
        home: StemIsolationScreen(provider: studioProvider),
      ),
    );
  }

  testWidgets(
    'toggles stem matrix channels, submits async job, refreshes status, and plays GridFS stem stream',
    (tester) async {
      final studioProvider = StudioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(studioProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(buildApp(studioProvider));
      await tester.pumpAndSettle();

      expect(find.text('Stem Studio'), findsOneWidget);
      expect(find.text('Hyperfocus Pulse 04'), findsOneWidget);

      // Scroll to Stem Isolation Matrix and disable 'other'.
      await tester.drag(
        find.byKey(const Key('stem_isolation_scroll_view')),
        const Offset(0, -480),
      );
      await tester.pumpAndSettle();

      expect(find.text('4-Stems On'), findsOneWidget);
      await tester.tap(find.byKey(const Key('stem_matrix_tile_other')));
      await tester.pumpAndSettle();
      expect(find.text('3-Stems On'), findsOneWidget);

      // Submit async stem job.
      await tester.drag(
        find.byKey(const Key('stem_isolation_scroll_view')),
        const Offset(0, -240),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stem_submit_button')));
      await tester.pump(const Duration(milliseconds: 150));

      expect(fakeRepository.lastTrackId, 'trk_source_1');
      expect(fakeRepository.lastSelectedStems, isNot(contains('other')));
      expect(find.text('QUEUED'), findsOneWidget);

      // Scroll to active job card and check status -> completes with GridFS streams.
      await tester.drag(
        find.byKey(const Key('stem_isolation_scroll_view')),
        const Offset(0, -240),
      );
      await tester.pump(const Duration(milliseconds: 120));

      await tester.tap(find.byKey(const Key('stem_refresh_status_button')));
      await tester.pumpAndSettle();

      expect(find.text('STEMS READY'), findsOneWidget);

      // Tap isolated VOCALS stem channel to stream via shared PlayerProvider.
      await tester.tap(
        find.byKey(const Key('stem_result_play_stu_stem_job_1_vocals')),
      );
      await tester.pump(const Duration(milliseconds: 150));

      expect(
        stubAudioPlayer.playedUrls.first,
        endsWith('/api/v1/media/med_vocals_1/stream'),
      );
      expect(playerProvider.state.currentTrack?.title, contains('Vocals'));
    },
  );

  testWidgets('cancels an active async stem job cleanly', (tester) async {
    final studioProvider = StudioProvider(
      repository: fakeRepository,
      readAccessToken: () async => 'test-token',
    );
    addTearDown(studioProvider.dispose);

    await tester.pumpWidget(buildApp(studioProvider));
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const Key('stem_isolation_scroll_view')),
      const Offset(0, -720),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('stem_submit_button')));
    await tester.pump(const Duration(milliseconds: 120));

    await tester.drag(
      find.byKey(const Key('stem_isolation_scroll_view')),
      const Offset(0, -240),
    );
    await tester.pump(const Duration(milliseconds: 120));

    await tester.tap(find.byKey(const Key('stem_cancel_job_button')));
    await tester.pumpAndSettle();

    expect(fakeRepository.cancelledCalled, isTrue);
    expect(find.text('CANCELLED'), findsOneWidget);
  });

  testWidgets(
    'surfaces real backend 503 failure without simulating stems and validates Text to Stems prompt',
    (tester) async {
      fakeRepository.stemEngineConfigured = false;
      final studioProvider = StudioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(studioProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(buildApp(studioProvider));
      await tester.pumpAndSettle();

      expect(find.text('STEM ENGINE OFFLINE'), findsOneWidget);

      // Switch to Text to Stems mode and verify empty prompt validation.
      await tester.tap(find.byKey(const Key('stem_mode_prompt')));
      await tester.pumpAndSettle();

      await tester.drag(
        find.byKey(const Key('stem_isolation_scroll_view')),
        const Offset(0, -760),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('stem_submit_button')));
      await tester.pumpAndSettle();
      expect(studioProvider.activeStemTask, isNull);

      // Scroll back up, populate prompt via dice button, and submit -> 503 error.
      await tester.drag(
        find.byKey(const Key('stem_isolation_scroll_view')),
        const Offset(0, 760),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stem_prompt_dice_button')));
      await tester.pumpAndSettle();

      await tester.drag(
        find.byKey(const Key('stem_isolation_scroll_view')),
        const Offset(0, -760),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('stem_submit_button')));
      await tester.pumpAndSettle();

      expect(studioProvider.actionErrorMessage, contains('not configured'));
      expect(studioProvider.activeStemTask, isNull);
    },
  );
}
