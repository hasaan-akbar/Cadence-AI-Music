import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/artist/providers/artist_provider.dart';
import 'package:cadence_ai/features/artist/repositories/artist_repository.dart';
import 'package:cadence_ai/features/artist/screens/artist_discography_screen.dart';
import 'package:cadence_ai/features/artist/services/artist_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubDiscographyService extends ArtistService {
  _StubDiscographyService({this.error});

  Object? error;
  final List<String> requestedTypes = <String>[];
  final List<String> requestedSorts = <String>[];
  final List<int> requestedPages = <int>[];
  final List<String> toggledAlbumSaves = <String>[];
  final Set<String> savedIds = <String>{};

  static final List<Map<String, dynamic>> _allReleases = <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'alb_1',
      'title': 'Cybernetic Drift',
      'artistId': 'art_1',
      'artistName': 'Kaelen Vance',
      'coverUrl': '',
      'releaseYear': 2026,
      'releaseType': 'album',
      'genres': <String>['Synthwave'],
      'trackIds': <String>['t1', 't2', 't3', 't4', 't5', 't6', 't7', 't8'],
      'trackCount': 8,
    },
    <String, dynamic>{
      'id': 'alb_2',
      'title': 'Synthetic Echoes',
      'artistId': 'art_1',
      'artistName': 'Kaelen Vance',
      'coverUrl': '',
      'releaseYear': 2025,
      'releaseType': 'single',
      'genres': <String>['Synthwave'],
      'trackIds': <String>['t9'],
      'trackCount': 1,
    },
    <String, dynamic>{
      'id': 'alb_3',
      'title': 'Nocturnal Matrix',
      'artistId': 'art_1',
      'artistName': 'Kaelen Vance',
      'coverUrl': '',
      'releaseYear': 2023,
      'releaseType': 'album',
      'genres': <String>['Dark Ambient'],
      'trackIds': <String>['t10', 't11', 't12', 't13', 't14', 't15', 't16'],
      'trackCount': 7,
    },
  ];

  @override
  Future<Map<String, dynamic>?> fetchArtistDiscography(
    String artistId, {
    String? accessToken,
    String type = 'all',
    String sort = 'latest',
    String? query,
    int page = 1,
    int limit = 20,
  }) async {
    requestedTypes.add(type);
    requestedSorts.add(sort);
    requestedPages.add(page);
    if (error != null) throw error!;
    if (artistId == 'missing') {
      throw const NetworkException('Artist not found.', statusCode: 404);
    }

    var filtered = List<Map<String, dynamic>>.of(_allReleases);
    if (type == 'albums') {
      filtered = filtered.where((r) => r['releaseType'] == 'album').toList();
    } else if (type == 'singles_eps') {
      filtered = filtered
          .where(
            (r) => r['releaseType'] == 'single' || r['releaseType'] == 'ep',
          )
          .toList();
    }
    if (sort == 'oldest') {
      filtered.sort(
        (a, b) => (a['releaseYear'] as int).compareTo(b['releaseYear'] as int),
      );
    } else if (sort == 'alphabetical') {
      filtered.sort(
        (a, b) => (a['title'] as String).compareTo(b['title'] as String),
      );
    }

    // Simulate 2-item pages when type == 'all' and sort == 'latest' to test pagination.
    final pageLimit = (type == 'all' && sort == 'latest') ? 2 : 20;
    final offset = (page - 1) * pageLimit;
    final slice = filtered.skip(offset).take(pageLimit).toList();
    final totalPages = (filtered.length / pageLimit).ceil();

    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'artist': <String, dynamic>{
          'id': artistId,
          'name': 'Kaelen Vance',
          'verified': true,
          'genres': <String>['Synthwave', 'Dark Ambient'],
        },
        'activeFilter': type,
        'activeSort': sort,
        'query': query,
        'counts': const <String, dynamic>{
          'all': 3,
          'albums': 2,
          'singlesEps': 1,
          'compilations': 0,
          'totalTracks': 16,
        },
        'eras': const <Map<String, dynamic>>[
          <String, dynamic>{
            'year': 2023,
            'releaseCount': 1,
            'primaryGenre': 'Dark Ambient',
          },
          <String, dynamic>{
            'year': 2025,
            'releaseCount': 1,
            'primaryGenre': 'Synthwave',
          },
          <String, dynamic>{
            'year': 2026,
            'releaseCount': 1,
            'primaryGenre': 'Synthwave',
          },
        ],
        'pagination': <String, dynamic>{
          'page': page,
          'limit': pageLimit,
          'totalItems': filtered.length,
          'totalPages': totalPages,
          'hasMore': page < totalPages,
        },
        'releases': <Map<String, dynamic>>[
          for (final item in slice)
            <String, dynamic>{
              ...item,
              'isSaved': savedIds.contains(item['id']),
            },
        ],
      },
    };
  }

  @override
  Future<bool> toggleSavedAlbum({
    required String albumId,
    required String accessToken,
  }) async {
    toggledAlbumSaves.add(albumId);
    if (savedIds.contains(albumId)) {
      savedIds.remove(albumId);
      return false;
    }
    savedIds.add(albumId);
    return true;
  }
}

Widget _discographyHarness({
  required String artistId,
  required ArtistProvider artistProvider,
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
      home: ArtistDiscographyScreen(
        artistId: artistId,
        provider: artistProvider,
      ),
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
  group('ArtistDiscographyScreen Integration', () {
    testWidgets(
      'renders timeline, year-grouped releases, pagination, filtering, sorting, save toggle, and album navigation',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubDiscographyService();
        final artistProvider = ArtistProvider(
          repository: ArtistRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          artistProvider.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _discographyHarness(
            artistId: 'art_1',
            artistProvider: artistProvider,
            player: player,
            queue: queue,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Kaelen Vance'), findsOneWidget);
        expect(find.text('3 Releases • 16 Tracks'), findsOneWidget);
        expect(find.text('Catalog Progression'), findsOneWidget);
        expect(find.text('Cybernetic Drift'), findsOneWidget);
        expect(find.text('Nocturnal Matrix'), findsNothing);

        // Save featured release.
        await tester.tap(find.byTooltip('Save album').first);
        await tester.pumpAndSettle();
        expect(service.toggledAlbumSaves, contains('alb_1'));
        expect(artistProvider.discographyReleases.first.isSaved, isTrue);

        // Load page 2 via pagination CTA.
        await tester.scrollUntilVisible(
          find.textContaining('Load More Releases'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('Load More Releases'));
        await tester.pumpAndSettle();
        expect(service.requestedPages, contains(2));
        expect(artistProvider.discographyReleases, hasLength(3));

        // Scroll back to top and filter by EPs & Singles.
        await tester.scrollUntilVisible(
          find.text('EPs & Singles (1)'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('EPs & Singles (1)'));
        await tester.pumpAndSettle();
        expect(service.requestedTypes.last, 'singles_eps');
        expect(find.text('Synthetic Echoes'), findsOneWidget);
        expect(find.text('Cybernetic Drift'), findsNothing);

        // Switch to List layout & tap release -> navigates to AlbumDetails.
        await tester.tap(find.byTooltip('List layout'));
        await tester.pumpAndSettle();
        expect(artistProvider.isDiscographyGridView, isFalse);

        await tester.tap(find.text('Synthetic Echoes'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.albumDetails} alb_2'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'supports chronological sort CTA and prompts guests to Sign In on save without firing write calls',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubDiscographyService();
        final artistProvider = ArtistProvider(
          repository: ArtistRepository(service: service),
          readAccessToken: () async => null,
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          artistProvider.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _discographyHarness(
            artistId: 'art_1',
            artistProvider: artistProvider,
            player: player,
            queue: queue,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Browse Chronologically'));
        await tester.pumpAndSettle();
        expect(service.requestedSorts.last, 'oldest');
        expect(find.text('Viewing Chronologically'), findsOneWidget);

        await tester.tap(find.byTooltip('Save album').first);
        await tester.pumpAndSettle();
        expect(service.toggledAlbumSaves, isEmpty);
        expect(
          find.text('Sign in to save releases to your library.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('handles network error retry and recovers cleanly', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubDiscographyService(
        error: const NetworkException('Catalog service unavailable'),
      );
      final artistProvider = ArtistProvider(
        repository: ArtistRepository(service: service),
        readAccessToken: () async => null,
      );
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        artistProvider.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _discographyHarness(
          artistId: 'art_1',
          artistProvider: artistProvider,
          player: player,
          queue: queue,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Catalog service unavailable'),
        findsOneWidget,
      );
      service.error = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Cybernetic Drift'), findsOneWidget);
    });
  });
}
