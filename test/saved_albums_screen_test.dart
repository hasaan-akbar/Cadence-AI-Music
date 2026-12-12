import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/library/providers/library_provider.dart';
import 'package:cadence_ai/features/library/repositories/library_repository.dart';
import 'package:cadence_ai/features/library/screens/saved_albums_screen.dart';
import 'package:cadence_ai/features/library/services/library_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubSavedAlbumsService extends LibraryService {
  _StubSavedAlbumsService({this.error, List<Map<String, dynamic>>? initial})
    : _savedAlbums = List<Map<String, dynamic>>.of(initial ?? _defaultAlbums);

  static final List<Map<String, dynamic>> _defaultAlbums =
      <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'alb_1',
          'title': 'Midnight Horizon',
          'artistId': 'art_1',
          'artistName': 'Kaelen Vance',
          'subtitle': 'Kaelen Vance',
          'artworkUrl': '',
          'coverUrl': '',
          'releaseYear': 2026,
          'genres': <String>['Synthwave'],
          'trackIds': <String>['trk_1', 'trk_2'],
          'trackCount': 2,
          'category': 'album',
        },
        <String, dynamic>{
          'id': 'alb_2',
          'title': 'Analog Drift',
          'artistId': 'art_2',
          'artistName': 'Static Reverie',
          'subtitle': 'Static Reverie',
          'artworkUrl': '',
          'coverUrl': '',
          'releaseYear': 2024,
          'genres': <String>['Tape Lo-Fi'],
          'trackIds': <String>['trk_3', 'trk_4', 'trk_5'],
          'trackCount': 3,
          'category': 'album',
        },
      ];

  static final Map<String, Map<String, dynamic>> _catalog =
      <String, Map<String, dynamic>>{
        'alb_1': _defaultAlbums[0],
        'alb_2': _defaultAlbums[1],
        'alb_3': <String, dynamic>{
          'id': 'alb_3',
          'title': 'Obsidian Monolith',
          'artistId': 'art_3',
          'artistName': 'Aura Pulse',
          'subtitle': 'Aura Pulse',
          'artworkUrl': '',
          'coverUrl': '',
          'releaseYear': 2025,
          'genres': <String>['Ambient'],
          'trackIds': <String>['trk_6', 'trk_7'],
          'trackCount': 2,
          'category': 'album',
        },
      };

  final List<Map<String, dynamic>> _savedAlbums;
  Object? error;
  final List<String> fetchedSorts = <String>[];
  final List<String?> fetchedGenres = <String?>[];
  final List<String> savedIds = <String>[];
  final List<String> unsavedIds = <String>[];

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
          'likedTracks': 0,
          'aiSyntheses': 0,
          'savedAlbums': _savedAlbums.length,
          'followedArtists': 0,
          'recentActivity': 0,
          'downloads': 0,
          'totalSaved': _savedAlbums.length,
        },
        'items': _savedAlbums,
        'playlists': <Object>[],
        'likedTracks': <Object>[],
        'aiSyntheses': <Object>[],
        'savedAlbums': _savedAlbums,
        'followedArtists': <Object>[],
        'recentActivity': <Object>[],
      },
    };
  }

  @override
  Future<Map<String, dynamic>> fetchSavedAlbums({
    required String accessToken,
    String sort = 'recent',
    String? genre,
    String? query,
    int limit = 100,
  }) async {
    fetchedSorts.add(sort);
    fetchedGenres.add(genre);
    if (error != null) throw error!;

    var filtered = List<Map<String, dynamic>>.of(_savedAlbums);
    if (genre != null && genre.isNotEmpty) {
      filtered = filtered
          .where((a) => (a['genres'] as List).contains(genre))
          .toList();
    }
    if (query != null && query.isNotEmpty) {
      final needle = query.toLowerCase();
      filtered = filtered
          .where(
            (a) =>
                (a['title'] as String).toLowerCase().contains(needle) ||
                (a['artistName'] as String).toLowerCase().contains(needle),
          )
          .toList();
    }
    if (sort == 'alphabetical') {
      filtered.sort(
        (a, b) => (a['title'] as String).compareTo(b['title'] as String),
      );
    } else if (sort == 'release_year') {
      filtered.sort(
        (a, b) => ((b['releaseYear'] as int?) ?? 0).compareTo(
          (a['releaseYear'] as int?) ?? 0,
        ),
      );
    }

    final totalTracks = _savedAlbums.fold<int>(
      0,
      (sum, a) => sum + ((a['trackCount'] as int?) ?? 0),
    );
    final genres = <String>{
      for (final a in _savedAlbums)
        for (final g in (a['genres'] as List).cast<String>()) g,
    }.toList();

    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'activeSort': sort,
        'activeGenre': genre,
        'query': query,
        'totalCount': _savedAlbums.length,
        'filteredCount': filtered.length,
        'totalTracks': totalTracks,
        'availableGenres': genres,
        'albums': filtered,
      },
    };
  }

  @override
  Future<bool> saveAlbum({
    required String albumId,
    required String accessToken,
  }) async {
    savedIds.add(albumId);
    final album = _catalog[albumId];
    if (album != null && !_savedAlbums.any((a) => a['id'] == albumId)) {
      _savedAlbums.insert(0, album);
    }
    return true;
  }

  @override
  Future<bool> unsaveAlbum({
    required String albumId,
    required String accessToken,
  }) async {
    unsavedIds.add(albumId);
    _savedAlbums.removeWhere((a) => a['id'] == albumId);
    return false;
  }

  @override
  Future<List<Map<String, dynamic>>> searchCatalogAlbums({
    required String query,
    String? accessToken,
    int limit = 15,
  }) async {
    final needle = query.toLowerCase();
    return _catalog.values
        .where(
          (a) =>
              (a['title'] as String).toLowerCase().contains(needle) ||
              (a['artistName'] as String).toLowerCase().contains(needle),
        )
        .toList(growable: false);
  }
}

Widget _albumsHarness({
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
      home: SavedAlbumsScreen(provider: library),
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
  group('SavedAlbumsScreen Integration', () {
    testWidgets(
      'enforces guest sign-in gate without issuing unauthenticated API calls (SRS BR-001)',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubSavedAlbumsService();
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
          _albumsHarness(library: library, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sign in to view Saved Albums'), findsOneWidget);
        expect(service.fetchedSorts, isEmpty);

        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();
        expect(find.text('ROUTE ${RouteNames.signIn} '), findsOneWidget);
      },
    );

    testWidgets(
      'renders saved albums in grid & list views, navigates to AlbumDetails, and syncs unsave+Undo with Main Library',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubSavedAlbumsService();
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
        expect(library.counts.savedAlbums, 2);

        await tester.pumpWidget(
          _albumsHarness(library: library, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        expect(find.text('2 Albums • 5 Tracks'), findsOneWidget);
        expect(find.text('Midnight Horizon'), findsOneWidget);
        expect(find.text('Analog Drift'), findsOneWidget);

        // Switch to List View and verify AlbumModel fields render cleanly.
        await tester.tap(find.byTooltip('List View'));
        await tester.pumpAndSettle();
        expect(library.isAlbumsGridView, isFalse);

        // Unsave first album -> syncs Main Library counts to 1.
        await tester.tap(find.byTooltip('Remove from Saved Albums').first);
        await tester.pumpAndSettle();
        expect(service.unsavedIds, contains('alb_1'));
        expect(library.savedAlbumEntries, hasLength(1));
        expect(library.counts.savedAlbums, 1);

        // Undo snackbar re-saves alb_1 via POST /api/v1/library/albums/alb_1.
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(service.savedIds, contains('alb_1'));
        expect(library.savedAlbumEntries, hasLength(2));
        expect(library.counts.savedAlbums, 2);

        // Tapping album navigates to AlbumDetails with album.id.
        await tester.tap(find.text('Midnight Horizon'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.albumDetails} alb_1'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'supports genre chips, sorting sheet, and saving a catalog album',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubSavedAlbumsService();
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
          _albumsHarness(library: library, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        // Filter by Synthwave genre chip.
        await tester.tap(find.text('Synthwave'));
        await tester.pumpAndSettle();
        expect(service.fetchedGenres.last, 'Synthwave');
        expect(find.text('Midnight Horizon'), findsOneWidget);
        expect(find.text('Analog Drift'), findsNothing);

        // Reset to All.
        await tester.tap(find.text('All (2)'));
        await tester.pumpAndSettle();
        expect(find.text('Analog Drift'), findsOneWidget);

        // Sort by Release Year.
        await tester.tap(find.text('Recently Saved'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Release Year (Newest)'));
        await tester.pumpAndSettle();
        expect(service.fetchedSorts.last, 'release_year');

        // Open Save Catalog Album sheet and save alb_3.
        await tester.tap(find.byTooltip('Save album'));
        await tester.pumpAndSettle();
        expect(find.text('Save Catalog Album'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(
            TextField,
            'Search catalog albums by title or artist...',
          ),
          'Obsidian',
        );
        await tester.tap(find.byTooltip('Search albums'));
        await tester.pumpAndSettle();

        expect(find.text('Obsidian Monolith'), findsOneWidget);
        await tester.tap(find.byTooltip('Save to Library'));
        await tester.pumpAndSettle();
        expect(service.savedIds, contains('alb_3'));
        expect(library.savedAlbumsPayload.totalCount, 3);
      },
    );

    testWidgets('handles expired session error state and routes to Sign In', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubSavedAlbumsService(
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
        _albumsHarness(library: library, player: player, queue: queue),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Your session expired'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('ROUTE ${RouteNames.signIn} '), findsOneWidget);
    });

    testWidgets('renders honest empty state when user has 0 saved albums', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubSavedAlbumsService(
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
        _albumsHarness(library: library, player: player, queue: queue),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Saved Albums Yet'), findsOneWidget);
      expect(find.text('0 Albums'), findsOneWidget);
      expect(find.text('Save Albums'), findsOneWidget);
    });
  });
}
