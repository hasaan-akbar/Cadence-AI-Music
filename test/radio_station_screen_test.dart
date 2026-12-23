import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_radio/models/radio_station_model.dart';
import 'package:cadence_ai/features/ai_radio/providers/radio_provider.dart';
import 'package:cadence_ai/features/ai_radio/repositories/radio_repository.dart';
import 'package:cadence_ai/features/ai_radio/screens/ai_radio_screen.dart';
import 'package:cadence_ai/features/ai_radio/screens/radio_station_screen.dart';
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
  int pauseCount = 0;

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
  Future<void> pause() async {
    pauseCount++;
    _status.add(PlaybackStatus.paused);
  }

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

class _FakeStationRepository extends RadioRepository {
  _FakeStationRepository();

  bool failNextDetails = false;
  bool unauthorizedNextDetails = false;
  final List<String> fetchedDetailIds = <String>[];

  static const TrackModel track1 = TrackModel(
    id: 'trk_1',
    title: 'Midnight Arpeggio',
    artistId: 'art_kaelen',
    artistName: 'Kaelen Vance',
    albumTitle: 'Neon Nocturnes',
    audioUrl: 'https://cdn.cadence.local/midnight-arpeggio.mp3',
    durationSeconds: 220,
  );

  static const TrackModel track2 = TrackModel(
    id: 'trk_2',
    title: 'Warm Tape Loop',
    artistId: 'art_nadia',
    artistName: 'Nadia Noor',
    albumTitle: 'Quiet Desk',
    audioUrl: 'https://cdn.cadence.local/warm-tape-loop.mp3',
    durationSeconds: 195,
  );

  static const RadioStationModel featuredStation = RadioStationModel(
    id: 'rad_featured',
    name: 'Synaptic Infinite Radio',
    category: 'curated',
    description: 'Continuous analog synthwave and modular electronic rotation.',
    tagLabel: 'Featured Mix',
    seedPrompt: 'late night analog synthwave drift',
    genres: <String>['Synthwave', 'Electronic'],
    moods: <String>['Focused', 'Nocturnal'],
    trackIds: <String>['trk_1', 'trk_2'],
    trackCount: 2,
    minBpm: 118,
    maxBpm: 128,
    noveltyRatio: 72,
    isFeatured: true,
  );

  @override
  Future<RadioStationsHubPayload> fetchStationsHub({
    String category = 'all',
    String? query,
    String? accessToken,
  }) async {
    return const RadioStationsHubPayload(
      stations: <RadioStationModel>[featuredStation],
      featured: featuredStation,
      categories: <RadioCategorySummary>[
        RadioCategorySummary(key: 'all', label: 'All Stations', count: 1),
      ],
      activeCategory: 'all',
      isAuthenticated: true,
    );
  }

  @override
  Future<RadioStationPlaybackPayload> fetchStationTracks(
    String stationId, {
    String? accessToken,
  }) async {
    fetchedDetailIds.add(stationId);
    if (unauthorizedNextDetails) {
      unauthorizedNextDetails = false;
      throw const UnauthorizedNetworkException(
        'Sign in to listen to this private custom station.',
      );
    }
    if (failNextDetails) {
      failNextDetails = false;
      throw const NetworkException('Station details unavailable right now.');
    }
    return const RadioStationPlaybackPayload(
      station: featuredStation,
      tracks: <TrackModel>[track1, track2],
    );
  }
}

void main() {
  late _StubAudioPlayer stubAudioPlayer;
  late _StubAudioSession stubAudioSession;
  late QueueProvider queueProvider;
  late PlayerProvider playerProvider;
  late _FakeStationRepository fakeRepository;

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
    fakeRepository = _FakeStationRepository();
  });

  tearDown(() {
    playerProvider.dispose();
  });

  Widget buildApp({
    required RadioProvider radioProvider,
    required Widget home,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
        ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
        ChangeNotifierProvider<RadioProvider>.value(value: radioProvider),
      ],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: home,
        routes: <String, WidgetBuilder>{
          RouteNames.radioStation: (_) =>
              RadioStationScreen(provider: radioProvider),
        },
      ),
    );
  }

  testWidgets(
    'displays station metadata, description, genres/moods, playback info, and track rotation',
    (tester) async {
      final radioProvider = RadioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(radioProvider.dispose);
    addTearDown(playerProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(
        buildApp(
          radioProvider: radioProvider,
          home: RadioStationScreen(
            stationId: 'rad_featured',
            provider: radioProvider,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(fakeRepository.fetchedDetailIds, contains('rad_featured'));
      expect(find.text('Synaptic Infinite Radio'), findsOneWidget);
      expect(
        find.text(
          'Continuous analog synthwave and modular electronic rotation.',
        ),
        findsOneWidget,
      );
      expect(find.text('118–128 BPM'), findsOneWidget);
      expect(find.text('72% Discovery'), findsOneWidget);
      expect(find.text('Synthwave'), findsOneWidget);
      expect(find.text('Nocturnal'), findsOneWidget);
      expect(find.text('Shared Playback Session'), findsOneWidget);

      await tester.drag(
        find.byKey(const Key('radio_station_details_scroll')),
        const Offset(0, -340),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tracks in Rotation'), findsOneWidget);
      expect(find.text('Midnight Arpeggio'), findsOneWidget);
      expect(find.text('Warm Tape Loop'), findsOneWidget);
    },
  );

  testWidgets(
    'plays station via shared PlayerProvider & QueueProvider, updates LIVE status, shows MiniPlayer, and toggles pause',
    (tester) async {
      final radioProvider = RadioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(radioProvider.dispose);
    addTearDown(playerProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(
        buildApp(
          radioProvider: radioProvider,
          home: RadioStationScreen(
            stationId: 'rad_featured',
            provider: radioProvider,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(
        find.byKey(const Key('radio_station_details_scroll')),
        const Offset(0, -140),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('radio_station_play_all_button')));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 120));

      expect(stubAudioPlayer.playedTrackIds, contains('trk_1'));
      expect(playerProvider.state.currentTrack?.id, 'trk_1');
      expect(playerProvider.state.contextLabel, 'Synaptic Infinite Radio');
      expect(queueProvider.length, 2);
      expect(find.byKey(const Key('mini_player_container')), findsOneWidget);
      expect(find.text('Pause Station'), findsOneWidget);

      // Pause via the same primary button.
      await tester.tap(find.byKey(const Key('radio_station_play_all_button')));
      await tester.pump(const Duration(milliseconds: 120));
      expect(stubAudioPlayer.pauseCount, greaterThanOrEqualTo(1));
      expect(find.text('Resume Station'), findsOneWidget);
    },
  );

  testWidgets('tapping an individual track plays from that track index', (
    tester,
  ) async {
    final radioProvider = RadioProvider(
      repository: fakeRepository,
      readAccessToken: () async => 'test-token',
    );
    addTearDown(radioProvider.dispose);
    addTearDown(playerProvider.dispose);

    await tester.pumpWidget(
      buildApp(
        radioProvider: radioProvider,
        home: RadioStationScreen(
          stationId: 'rad_featured',
          provider: radioProvider,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.drag(
      find.byKey(const Key('radio_station_details_scroll')),
      const Offset(0, -420),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('radio_station_track_trk_2')));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.pump(const Duration(milliseconds: 120));

    expect(playerProvider.state.currentTrack?.id, 'trk_2');
    expect(queueProvider.currentIndex, 1);
    expect(queueProvider.length, 2);
  });

  testWidgets('handles network error with Retry and recovers cleanly', (
    tester,
  ) async {
    fakeRepository.failNextDetails = true;
    final radioProvider = RadioProvider(
      repository: fakeRepository,
      readAccessToken: () async => 'test-token',
    );
    addTearDown(radioProvider.dispose);
    addTearDown(playerProvider.dispose);

    await tester.pumpWidget(
      buildApp(
        radioProvider: radioProvider,
        home: RadioStationScreen(
          stationId: 'rad_featured',
          provider: radioProvider,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Station details unavailable right now.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Synaptic Infinite Radio'), findsOneWidget);
  });

  testWidgets(
    'navigates from AiRadioScreen featured card to RadioStationScreen',
    (tester) async {
      final radioProvider = RadioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(radioProvider.dispose);
    addTearDown(playerProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(
        buildApp(
          radioProvider: radioProvider,
          home: AiRadioScreen(provider: radioProvider),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const Key('featured_radio_details_link_rad_featured')),
      );
      await tester.pumpAndSettle();

      expect(find.text('AI Radio Station'), findsOneWidget);
      expect(find.text('Shared Playback Session'), findsOneWidget);
    },
  );
}
