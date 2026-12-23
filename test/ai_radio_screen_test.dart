import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_radio/models/radio_station_model.dart';
import 'package:cadence_ai/features/ai_radio/providers/radio_provider.dart';
import 'package:cadence_ai/features/ai_radio/repositories/radio_repository.dart';
import 'package:cadence_ai/features/ai_radio/screens/ai_radio_screen.dart';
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

class _FakeRadioRepository extends RadioRepository {
  _FakeRadioRepository();

  bool failNextFetch = false;
  bool returnEmpty = false;
  final List<String> requestedCategories = <String>[];
  final List<String> tunedStationIds = <String>[];
  String? lastCreatedPrompt;
  int? lastNoveltyRatio;
  int? lastMinBpm;
  int? lastMaxBpm;

  static const TrackModel track1 = TrackModel(
    id: 'trk_1',
    title: 'Sub-Atmospheric Entry',
    artistId: 'art_kaelen',
    artistName: 'Kaelen Vance',
    audioUrl: 'https://cdn.cadence.local/sub-atmospheric.mp3',
    durationSeconds: 245,
  );

  static const TrackModel track2 = TrackModel(
    id: 'trk_2',
    title: 'Warm Tape Loop',
    artistId: 'art_nadia',
    artistName: 'Nadia Noor',
    audioUrl: 'https://cdn.cadence.local/warm-tape.mp3',
    durationSeconds: 195,
  );

  final List<RadioStationModel> _allStations = const <RadioStationModel>[
    RadioStationModel(
      id: 'rad_featured',
      name: 'Synaptic Infinite Radio',
      category: 'curated',
      description: 'Continuous synthwave and modular electronic rotation.',
      tagLabel: 'Featured Mix',
      genres: <String>['Synthwave', 'Electronic'],
      trackIds: <String>['trk_1', 'trk_2'],
      trackCount: 2,
      minBpm: 118,
      maxBpm: 128,
      isFeatured: true,
    ),
    RadioStationModel(
      id: 'rad_focus_1',
      name: 'Deep Alpha Focus FM',
      category: 'focus',
      description: 'Steady ambient beats for late-night coding sessions.',
      tagLabel: 'Focus',
      genres: <String>['Ambient', 'Lo-Fi'],
      trackIds: <String>['trk_2'],
      trackCount: 1,
      minBpm: 88,
      maxBpm: 102,
    ),
    RadioStationModel(
      id: 'rad_artist_1',
      name: 'Kaelen Vance Radio',
      category: 'artist_radio',
      description: 'Ethereal electro-acoustic soundscapes.',
      tagLabel: 'Artist Radio',
      artistId: 'art_kaelen',
      genres: <String>['Synthwave'],
      trackIds: <String>['trk_1'],
      trackCount: 1,
    ),
  ];

  @override
  Future<RadioStationsHubPayload> fetchStationsHub({
    String category = 'all',
    String? query,
    String? accessToken,
  }) async {
    requestedCategories.add(category);
    if (failNextFetch) {
      failNextFetch = false;
      throw const NetworkException('Radio service temporarily unavailable.');
    }
    if (returnEmpty) {
      return RadioStationsHubPayload(
        stations: const <RadioStationModel>[],
        categories: const <RadioCategorySummary>[
          RadioCategorySummary(key: 'all', label: 'All Stations', count: 0),
        ],
        activeCategory: category,
        isAuthenticated: accessToken != null,
      );
    }

    final filtered = category == 'all'
        ? _allStations
        : _allStations.where((s) => s.category == category).toList();

    return RadioStationsHubPayload(
      stations: filtered,
      featured: _allStations.first,
      categories: const <RadioCategorySummary>[
        RadioCategorySummary(key: 'all', label: 'All Stations', count: 3),
        RadioCategorySummary(
          key: 'curated',
          label: 'Curated Frequencies',
          count: 1,
        ),
        RadioCategorySummary(
          key: 'artist_radio',
          label: 'Artist Radios',
          count: 1,
        ),
        RadioCategorySummary(key: 'focus', label: 'Focus & Ambient', count: 1),
      ],
      activeCategory: category,
      isAuthenticated: accessToken != null,
    );
  }

  @override
  Future<RadioStationPlaybackPayload> fetchStationTracks(
    String stationId, {
    String? accessToken,
  }) async {
    tunedStationIds.add(stationId);
    final station = _allStations.firstWhere(
      (s) => s.id == stationId,
      orElse: () => _allStations.first,
    );
    return RadioStationPlaybackPayload(
      station: station,
      tracks: const <TrackModel>[track1, track2],
    );
  }

  @override
  Future<RadioStationPlaybackPayload> createCustomStation({
    required String prompt,
    String? name,
    int noveltyRatio = 68,
    int minBpm = 90,
    int maxBpm = 130,
    required String accessToken,
  }) async {
    lastCreatedPrompt = prompt;
    lastNoveltyRatio = noveltyRatio;
    lastMinBpm = minBpm;
    lastMaxBpm = maxBpm;

    final created = RadioStationModel(
      id: 'rad_custom_1',
      name: name ?? 'Midnight Lo-Fi Radio',
      category: 'custom',
      description: 'Prompt-seeded custom radio station',
      seedPrompt: prompt,
      tagLabel: 'Custom Radio',
      trackIds: const <String>['trk_2'],
      trackCount: 1,
      minBpm: minBpm,
      maxBpm: maxBpm,
      noveltyRatio: noveltyRatio,
      visibility: 'private',
      isOwned: true,
    );
    return RadioStationPlaybackPayload(
      station: created,
      tracks: const <TrackModel>[track2],
    );
  }
}

void main() {
  late _StubAudioPlayer stubAudioPlayer;
  late _StubAudioSession stubAudioSession;
  late QueueProvider queueProvider;
  late PlayerProvider playerProvider;
  late _FakeRadioRepository fakeRepository;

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
    fakeRepository = _FakeRadioRepository();
  });

  tearDown(() {
    playerProvider.dispose();
  });

  Widget buildTestApp(RadioProvider radioProvider) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
        ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
        ChangeNotifierProvider<RadioProvider>.value(value: radioProvider),
      ],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        home: AiRadioScreen(provider: radioProvider),
      ),
    );
  }

  testWidgets(
    'loads and displays featured station, category chips, curated stations, and artist radios',
    (tester) async {
      final radioProvider = RadioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(radioProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(buildTestApp(radioProvider));
      await tester.pumpAndSettle();

      expect(find.text('Harmonic AI Radio'), findsOneWidget);
      expect(find.text('Synaptic Infinite Radio'), findsOneWidget);
      expect(find.byKey(const Key('radio_category_chip_all')), findsOneWidget);
      expect(
        find.byKey(const Key('radio_category_chip_artist_radio')),
        findsOneWidget,
      );

      // Scroll down to verify curated stations and artist carousel render.
      await tester.drag(
        find.byKey(const Key('ai_radio_scroll_view')),
        const Offset(0, -520),
      );
      await tester.pumpAndSettle();

      expect(find.text('Deep Alpha Focus FM'), findsOneWidget);

      await tester.drag(
        find.byKey(const Key('ai_radio_scroll_view')),
        const Offset(0, -360),
      );
      await tester.pumpAndSettle();

      expect(find.text('Artist & Seed Radios'), findsOneWidget);
      expect(find.text('Kaelen Vance Radio'), findsOneWidget);
    },
  );

  testWidgets(
    'category chip triggers filtered reload and tuning into a station starts PlayerProvider playback',
    (tester) async {
      final radioProvider = RadioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(radioProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(buildTestApp(radioProvider));
      await tester.pumpAndSettle();

      // Switch to Artist Radios category chip.
      await tester.tap(
        find.byKey(const Key('radio_category_chip_artist_radio')),
      );
      await tester.pumpAndSettle();

      expect(fakeRepository.requestedCategories, contains('artist_radio'));

      // Reset to All Stations and tune into featured station.
      await tester.tap(find.byKey(const Key('radio_category_chip_all')));
      await tester.pumpAndSettle();

      // Ensure featured play button is cleanly in viewport before tapping.
      await tester.drag(
        find.byKey(const Key('ai_radio_scroll_view')),
        const Offset(0, -160),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('featured_station_play_button')));
      await tester.pump(const Duration(milliseconds: 120));
      await tester.pump(const Duration(milliseconds: 120));

      expect(fakeRepository.tunedStationIds, contains('rad_featured'));
      expect(stubAudioPlayer.playedTrackIds, contains('trk_1'));
      expect(playerProvider.state.currentTrack?.id, 'trk_1');
      expect(playerProvider.state.contextLabel, 'Synaptic Infinite Radio');
      expect(queueProvider.length, 2);

      // Scroll back to top to verify the live broadcast status bar updates to LIVE.
      await tester.drag(
        find.byKey(const Key('ai_radio_scroll_view')),
        const Offset(0, 200),
      );
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('LIVE'), findsOneWidget);
    },
  );

  testWidgets(
    'custom station synthesizer validates prompt and creates + plays custom station',
    (tester) async {
      final radioProvider = RadioProvider(
        repository: fakeRepository,
        readAccessToken: () async => 'test-token',
      );
      addTearDown(radioProvider.dispose);
      addTearDown(playerProvider.dispose);

      await tester.pumpWidget(buildTestApp(radioProvider));
      await tester.pumpAndSettle();

      // Scroll to bring synthesizer controls into viewport.
      await tester.drag(
        find.byKey(const Key('ai_radio_scroll_view')),
        const Offset(0, -480),
      );
      await tester.pumpAndSettle();

      // Empty prompt shows inline validation error.
      await tester.tap(find.byKey(const Key('ai_radio_synthesize_button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ai_radio_prompt_error')), findsOneWidget);

      // Enter valid prompt and synthesize.
      await tester.enterText(
        find.byKey(const Key('ai_radio_prompt_input')),
        'Midnight lo-fi focus beats',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('ai_radio_synthesize_button')));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 150));

      expect(fakeRepository.lastCreatedPrompt, 'Midnight lo-fi focus beats');
      expect(fakeRepository.lastNoveltyRatio, 68);
      expect(fakeRepository.lastMinBpm, 90);
      expect(fakeRepository.lastMaxBpm, 130);
      expect(playerProvider.state.currentTrack?.id, 'trk_2');
      expect(radioProvider.customStations.first.name, 'Midnight Lo-Fi Radio');
    },
  );

  testWidgets('renders error state with Retry and recovers on retry', (
    tester,
  ) async {
    fakeRepository.failNextFetch = true;
    final radioProvider = RadioProvider(
      repository: fakeRepository,
      readAccessToken: () async => 'test-token',
    );
    addTearDown(radioProvider.dispose);

    await tester.pumpWidget(buildTestApp(radioProvider));
    await tester.pumpAndSettle();

    expect(find.text('Radio service temporarily unavailable.'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Synaptic Infinite Radio'), findsOneWidget);
  });
}
