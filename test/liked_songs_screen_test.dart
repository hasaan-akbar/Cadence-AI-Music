import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/library/providers/library_provider.dart';
import 'package:cadence_ai/features/library/repositories/library_repository.dart';
import 'package:cadence_ai/features/library/screens/liked_songs_screen.dart';
import 'package:cadence_ai/features/library/services/library_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubLikedLibraryService extends LibraryService {
  _StubLikedLibraryService({this.error, List<Map<String, dynamic>>? initial})
    : _likedTracks = List<Map<String, dynamic>>.of(initial ?? _defaultTracks);

  static final List<Map<String, dynamic>> _defaultTracks =
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'trk_1',
          'title': 'Midnight Resonance',
          'artistId': 'art_1',
          'artistName': 'Kaelen Vance',
          'albumId': 'alb_1',
          'audioUrl': '/api/v1/media/trk_1/stream',
          'durationSeconds': 210,
          'genres': <String>['Synthwave'],
          'bpm': 124,
          'isAiSynthesized': true,
          'isLiked': true,
          'category': 'ai_synthesis',
        },
        <String, dynamic>{
          'id': 'trk_2',
          'title': 'Analog Rain',
          'artistId': 'art_2',
          'artistName': 'Static Reverie',
          'audioUrl': '/api/v1/media/trk_2/stream',
          'durationSeconds': 185,
          'genres': <String>['Tape Lo-Fi'],
          'bpm': 84,
          'isAiSynthesized': false,
          'isLiked': true,
          'category': 'song',
        },
      ];

  static final Map<String, Map<String, dynamic>> _catalog =
      <String, Map<String, dynamic>>{
        'trk_1': _defaultTracks[0],
        'trk_2': _defaultTracks[1],
        'trk_3': <String, dynamic>{
          'id': 'trk_3',
          'title': 'Obsidian Echo',
          'artistId': 'art_3',
          'artistName': 'Aura Pulse',
          'audioUrl': '/api/v1/media/trk_3/stream',
          'durationSeconds': 240,
          'genres': <String>['Ambient'],
          'bpm': 98,
          'isAiSynthesized': true,
          'isLiked': true,
          'category': 'ai_synthesis',
        },
      };

  final List<Map<String, dynamic>> _likedTracks;
  Object? error;
  final List<String> fetchedSorts = <String>[];
  final List<String> fetchedFilters = <String>[];
  final List<String> addedIds = <String>[];
  final List<String> removedIds = <String>[];
  final List<String> recordedPlays = <String>[];

  @override
  Future<Map<String, dynamic>> fetchLibrary({
    required String accessToken,
    String tab = 'all',
    String sort = 'recent',
    String? query,
    int limit = 50,
  }) async {
    if (error != null) throw error!;
    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'activeTab': tab,
        'activeSort': sort,
        'counts': <String, dynamic>{
          'playlists': 0,
          'likedTracks': _likedTracks.length,
          'aiSyntheses': _likedTracks
              .where((t) => t['isAiSynthesized'] == true)
              .length,
          'savedAlbums': 0,
          'followedArtists': 0,
          'recentActivity': 0,
          'downloads': 0,
          'totalSaved': _likedTracks.length,
        },
        'items': _likedTracks,
        'playlists': <Object>[],
        'likedTracks': _likedTracks,
        'aiSyntheses': _likedTracks
            .where((t) => t['isAiSynthesized'] == true)
            .toList(),
        'savedAlbums': <Object>[],
        'followedArtists': <Object>[],
        'recentActivity': <Object>[],
      },
    };
  }

  @override
  Future<Map<String, dynamic>> fetchLikedSongs({
    required String accessToken,
    String sort = 'recent',
    String filter = 'all',
    String? genre,
    String? query,
    int limit = 100,
  }) async {
    fetchedSorts.add(sort);
    fetchedFilters.add(genre != null ? '$filter:$genre' : filter);
    if (error != null) throw error!;

    var filtered = List<Map<String, dynamic>>.of(_likedTracks);
    if (filter == 'ai_synthesized') {
      filtered = filtered.where((t) => t['isAiSynthesized'] == true).toList();
    } else if (filter == 'genre' && genre != null) {
      filtered = filtered
          .where((t) => (t['genres'] as List).contains(genre))
          .toList();
    }
    if (query != null && query.isNotEmpty) {
      final needle = query.toLowerCase();
      filtered = filtered
          .where(
            (t) =>
                (t['title'] as String).toLowerCase().contains(needle) ||
                (t['artistName'] as String).toLowerCase().contains(needle),
          )
          .toList();
    }
    if (sort == 'alphabetical') {
      filtered.sort(
        (a, b) => (a['title'] as String).compareTo(b['title'] as String),
      );
    }

    final totalDuration = _likedTracks.fold<int>(
      0,
      (sum, t) => sum + (t['durationSeconds'] as int),
    );
    final genres = <String>{
      for (final t in _likedTracks)
        for (final g in (t['genres'] as List).cast<String>()) g,
    }.toList();

    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'activeSort': sort,
        'activeFilter': filter,
        'activeGenre': genre,
        'query': query,
        'totalCount': _likedTracks.length,
        'filteredCount': filtered.length,
        'totalDurationSeconds': totalDuration,
        'filteredDurationSeconds': filtered.fold<int>(
          0,
          (sum, t) => sum + (t['durationSeconds'] as int),
        ),
        'aiCount': _likedTracks
            .where((t) => t['isAiSynthesized'] == true)
            .length,
        'topGenres': genres.take(2).toList(),
        'availableGenres': genres,
        'tracks': filtered,
      },
    };
  }

  @override
  Future<bool> likeTrack({
    required String trackId,
    required String accessToken,
  }) async {
    addedIds.add(trackId);
    final track = _catalog[trackId];
    if (track != null && !_likedTracks.any((t) => t['id'] == trackId)) {
      _likedTracks.insert(0, track);
    }
    return true;
  }

  @override
  Future<bool> unlikeTrack({
    required String trackId,
    required String accessToken,
  }) async {
    removedIds.add(trackId);
    _likedTracks.removeWhere((t) => t['id'] == trackId);
    return false;
  }

  @override
  Future<List<Map<String, dynamic>>> searchCatalogTracks({
    required String query,
    String? accessToken,
    int limit = 15,
  }) async {
    final needle = query.toLowerCase();
    return _catalog.values
        .where(
          (t) =>
              (t['title'] as String).toLowerCase().contains(needle) ||
              (t['artistName'] as String).toLowerCase().contains(needle),
        )
        .toList(growable: false);
  }

  @override
  Future<void> recordPlay({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 30,
  }) async {
    recordedPlays.add(trackId);
  }
}

Widget _likedHarness({
  required LibraryProvider library,
  required PlayerProvider player,
  required QueueProvider queue,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<PlayerProvider>.value(value: player),
      ChangeNotifierProvider<QueueProvider>.value(value: queue),
    ],
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: LikedSongsScreen(provider: library),
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => Scaffold(
          appBar: AppBar(),
          body: Text('ROUTE ${settings.name} ${settings.arguments ?? ''}'),
        ),
      ),
    ),
  );
}

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('LikedSongsScreen Integration', () {
    testWidgets(
      'enforces guest sign-in gate without issuing unauthenticated API calls (SRS BR-001)',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubLikedLibraryService();
        final library = LibraryProvider(
          repository: LibraryRepository(service: service),
          readAccessToken: () async => null,
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          library.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _likedHarness(library: library, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sign in to view Liked Songs'), findsOneWidget);
        expect(service.fetchedSorts, isEmpty);

        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();
        expect(find.text('ROUTE ${RouteNames.signIn} '), findsOneWidget);
      },
    );

    testWidgets(
      'renders real counts, connects PlayerProvider & QueueProvider, supports remove+Undo and Main Library sync',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubLikedLibraryService();
        final library = LibraryProvider(
          repository: LibraryRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          library.dispose();
          player.dispose();
          queue.dispose();
        });

        // Preload Main Library overview to verify live cross-screen sync.
        await library.loadLibrary();
        expect(library.counts.likedTracks, 2);

        await tester.pumpWidget(
          _likedHarness(library: library, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        expect(find.text('2 Tracks • 6m'), findsOneWidget);
        expect(find.text('Midnight Resonance'), findsOneWidget);
        expect(find.text('Analog Rain'), findsOneWidget);
        expect(find.text('All (2)'), findsOneWidget);

        // Master Play starts playback, populates QueueProvider, records play, and shows MiniPlayer.
        await tester.tap(find.bySemanticsLabel('Play liked songs'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_1');
        expect(player.state.status, PlaybackStatus.playing);
        expect(queue.queue, hasLength(2));
        expect(service.recordedPlays, contains('trk_1'));

        // Pause via Master Pause CTA.
        await tester.tap(find.bySemanticsLabel('Pause liked songs'));
        await tester.pumpAndSettle();
        expect(player.state.status, PlaybackStatus.paused);

        // Toggle Shuffle.
        await tester.tap(find.byTooltip('Enable shuffle'));
        await tester.pumpAndSettle();
        expect(library.isShuffleEnabled, isTrue);

        // Remove first liked track -> syncs Main Library counts to 1.
        await tester.tap(find.byTooltip('Remove from Liked Songs').first);
        await tester.pumpAndSettle();
        expect(service.removedIds, contains('trk_1'));
        expect(library.likedSongs, hasLength(1));
        expect(library.counts.likedTracks, 1);

        // Undo snackbar re-adds the track via POST /api/v1/library/liked/trk_1.
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(service.addedIds, contains('trk_1'));
        expect(library.likedSongs, hasLength(2));
        expect(library.counts.likedTracks, 2);
      },
    );

    testWidgets(
      'supports filter chips, sorting sheet, inline search, and adding a catalog song',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubLikedLibraryService();
        final library = LibraryProvider(
          repository: LibraryRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          library.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _likedHarness(library: library, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        // Filter by AI Synthesized chip.
        await tester.tap(find.text('AI Synthesized (1)'));
        await tester.pumpAndSettle();
        expect(service.fetchedFilters.last, 'ai_synthesized');
        expect(find.text('Midnight Resonance'), findsOneWidget);
        expect(find.text('Analog Rain'), findsNothing);

        // Reset to All.
        await tester.tap(find.text('All (2)'));
        await tester.pumpAndSettle();
        expect(find.text('Analog Rain'), findsOneWidget);

        // Open Sort sheet and select Title (A–Z).
        await tester.tap(find.text('Recent'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Title (A–Z)'));
        await tester.pumpAndSettle();
        expect(service.fetchedSorts.last, 'alphabetical');

        // Open Add Songs sheet, search for Obsidian, and add trk_3.
        await tester.tap(find.byTooltip('Add songs'));
        await tester.pumpAndSettle();
        expect(find.text('Add to Liked Songs'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Search catalog tracks by title or artist...',
          ),
          'Obsidian',
        );
        await tester.tap(find.byTooltip('Search catalog'));
        await tester.pumpAndSettle();

        expect(find.text('Obsidian Echo'), findsOneWidget);
        await tester.tap(find.byTooltip('Add to Liked Songs'));
        await tester.pumpAndSettle();
        expect(service.addedIds, contains('trk_3'));
        expect(library.likedSongsPayload.totalCount, 3);
      },
    );

    testWidgets('handles expired session error state and routes to Sign In', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubLikedLibraryService(
        error: const UnauthorizedNetworkException('Session expired'),
      );
      final library = LibraryProvider(
        repository: LibraryRepository(service: service),
        readAccessToken: () async => 'expired.jwt',
      );
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        library.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _likedHarness(library: library, player: player, queue: queue),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Your session expired'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('ROUTE ${RouteNames.signIn} '), findsOneWidget);
    });

    testWidgets('renders honest empty state when user has 0 liked tracks', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubLikedLibraryService(
        initial: const <Map<String, dynamic>>[],
      );
      final library = LibraryProvider(
        repository: LibraryRepository(service: service),
        readAccessToken: () async => 'jwt.token',
      );
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        library.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _likedHarness(library: library, player: player, queue: queue),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Liked Songs Yet'), findsOneWidget);
      expect(find.text('0 Tracks'), findsOneWidget);
      expect(find.text('Add Songs'), findsOneWidget);
    });
  });
}
