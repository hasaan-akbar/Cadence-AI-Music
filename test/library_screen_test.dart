import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/library/providers/library_provider.dart';
import 'package:cadence_ai/features/library/repositories/library_repository.dart';
import 'package:cadence_ai/features/library/screens/library_screen.dart';
import 'package:cadence_ai/features/library/services/library_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubLibraryService extends LibraryService {
  _StubLibraryService({this.response, this.error});

  Map<String, dynamic>? response;
  Object? error;
  final List<String> fetchedTabs = <String>[];
  final List<String> fetchedSorts = <String>[];
  final List<String> toggledLikes = <String>[];
  final List<String> recordedPlays = <String>[];

  @override
  Future<Map<String, dynamic>> fetchLibrary({
    required String accessToken,
    String tab = 'all',
    String sort = 'recent',
    String? query,
    int limit = 50,
  }) async {
    fetchedTabs.add(tab);
    fetchedSorts.add(sort);
    if (error != null) throw error!;
    if (response != null) return response!;

    final playlists = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'pl_1',
        'title': 'Late Night Neural Drift',
        'subtitle': '2 tracks • AI Curated',
        'category': 'playlist',
        'trackCount': 2,
        'totalDurationSeconds': 420,
        'isAiGenerated': true,
      },
    ];
    final liked = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'trk_1',
        'title': 'Midnight Resonance',
        'subtitle': 'Kaelen Vance',
        'category': 'song',
        'artistId': 'art_1',
        'audioUrl': '/api/v1/media/trk_1/stream',
        'durationSeconds': 210,
        'bpm': 124,
        'isLiked': true,
      },
    ];
    final artists = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'art_1',
        'title': 'Kaelen Vance',
        'subtitle': 'Synthwave',
        'category': 'artist',
      },
    ];

    final items = switch (tab) {
      'playlists' => playlists,
      'liked' => liked,
      'downloads' => <Map<String, dynamic>>[],
      'artists' => artists,
      _ => <Map<String, dynamic>>[...playlists, ...liked],
    };

    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'activeTab': tab,
        'activeSort': sort,
        'query': query,
        'counts': <String, dynamic>{
          'playlists': 1,
          'likedTracks': 1,
          'aiSyntheses': 1,
          'savedAlbums': 0,
          'followedArtists': 1,
          'recentActivity': 1,
          'downloads': 0,
          'totalSaved': 3,
        },
        'items': items,
        'playlists': playlists,
        'likedTracks': liked,
        'aiSyntheses': playlists,
        'savedAlbums': <Object>[],
        'followedArtists': artists,
        'recentActivity': liked,
      },
    };
  }

  @override
  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) async {
    toggledLikes.add(trackId);
    return false;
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

Widget _libraryHarness({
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
      home: LibraryScreen(provider: library),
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
  group('LibraryScreen Main Library Integration', () {
    testWidgets(
      'enforces guest sign-in gate without issuing unauthenticated API calls (SRS BR-001)',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubLibraryService();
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
          _libraryHarness(library: library, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sign in to access your Library'), findsOneWidget);
        expect(service.fetchedTabs, isEmpty);

        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();
        expect(find.text('ROUTE ${RouteNames.signIn} '), findsOneWidget);
      },
    );

    testWidgets(
      'renders authenticated vault, switches tabs, sorts, plays liked tracks, and opens playlist details',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubLibraryService();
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
          _libraryHarness(library: library, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        expect(find.text('Library & Vault'), findsOneWidget);
        expect(find.text('3 Saved'), findsOneWidget);
        expect(find.text('Liked Songs'), findsOneWidget);
        expect(find.text('Resonant Artists • 1 Followed'), findsOneWidget);

        // Switch to Liked Tracks tab, verify Play All button, and play track.
        await tester.tap(find.text('Liked Tracks (1)'));
        await tester.pumpAndSettle();
        expect(service.fetchedTabs.last, 'liked');
        expect(find.text('Play All (1)'), findsOneWidget);

        await tester.tap(find.text('Midnight Resonance'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_1');
        expect(queue.queue, hasLength(1));
        expect(service.recordedPlays, contains('trk_1'));

        // Unlike track calls backend toggle endpoint.
        await tester.tap(find.byTooltip('Unlike track'));
        await tester.pumpAndSettle();
        expect(service.toggledLikes, contains('trk_1'));

        // Switch to Downloaded tab -> honest empty state + Open Offline Vault.
        await tester.ensureVisible(find.text('Downloaded').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Downloaded').first);
        await tester.pumpAndSettle();
        expect(service.fetchedTabs.last, 'downloads');
        expect(find.text('No Offline Downloads Yet'), findsOneWidget);

        // Open Sort bottom sheet and select Alphabetical (A–Z).
        await tester.tap(find.text('Recently Added'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Alphabetical (A–Z)'));
        await tester.pumpAndSettle();
        expect(service.fetchedSorts.last, 'alphabetical');

        // Switch to Playlists tab and tap playlist -> routes to PlaylistDetails.
        await tester.ensureVisible(find.text('Playlists'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Playlists'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Late Night Neural Drift'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.playlistDetails} pl_1'),
          findsOneWidget,
        );

        // Verify clearForSignOut immediately wipes private items.
        library.clearForSignOut();
        expect(library.items, isEmpty);
        expect(library.requiresAuth, isTrue);
      },
    );

    testWidgets('handles expired session error state and routes to Sign In', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubLibraryService(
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
        _libraryHarness(library: library, player: player, queue: queue),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Your session expired'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('ROUTE ${RouteNames.signIn} '), findsOneWidget);
    });

    testWidgets(
      'renders honest empty state for authenticated user with 0 items',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubLibraryService(
          response: const <String, dynamic>{
            'success': true,
            'data': <String, dynamic>{
              'activeTab': 'all',
              'activeSort': 'recent',
              'counts': <String, dynamic>{
                'playlists': 0,
                'likedTracks': 0,
                'aiSyntheses': 0,
                'savedAlbums': 0,
                'followedArtists': 0,
                'recentActivity': 0,
                'downloads': 0,
                'totalSaved': 0,
              },
              'items': <Object>[],
              'playlists': <Object>[],
              'likedTracks': <Object>[],
              'aiSyntheses': <Object>[],
              'savedAlbums': <Object>[],
              'followedArtists': <Object>[],
              'recentActivity': <Object>[],
            },
          },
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
          _libraryHarness(library: library, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        expect(find.text('Your Library is Empty'), findsOneWidget);
        expect(find.text('Create Playlist'), findsOneWidget);
      },
    );
  });
}
