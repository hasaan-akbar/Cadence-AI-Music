import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/home/providers/home_provider.dart';
import 'package:cadence_ai/features/home/repositories/home_repository.dart';
import 'package:cadence_ai/features/home/screens/home_screen.dart';
import 'package:cadence_ai/features/home/services/home_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubHomeService extends HomeService {
  _StubHomeService({this.feedResponse, this.error, this.likeResult = true});

  Map<String, dynamic>? feedResponse;
  Object? error;
  bool likeResult;

  final List<String?> fetchedCategories = <String?>[];
  final List<String> recordedTrackIds = <String>[];
  final List<String> likedTrackIds = <String>[];

  @override
  Future<Map<String, dynamic>> fetchHomeFeed({
    String? category,
    String? accessToken,
  }) async {
    fetchedCategories.add(category);
    if (error != null) throw error!;
    return feedResponse ?? _sampleFeed(activeCategory: category ?? 'All');
  }

  @override
  Future<void> recordRecentlyPlayed({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 0,
    String source = 'home_discovery',
  }) async {
    recordedTrackIds.add(trackId);
  }

  @override
  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) async {
    likedTrackIds.add(trackId);
    return likeResult;
  }
}

Map<String, dynamic> _sampleFeed({String activeCategory = 'All'}) {
  return <String, dynamic>{
    'success': true,
    'data': <String, dynamic>{
      'activeCategory': activeCategory,
      'categories': <String>[
        'All',
        'AI Synthesized',
        'Focus & Flow',
        'Late Night',
      ],
      'featured': <String, dynamic>{
        'id': 'trk_feat',
        'title': 'Hyperfocus Pulse 04',
        'artistId': 'art_1',
        'artistName': 'Cadence Neural',
        'audioUrl': '/api/v1/media/trk_feat/stream',
        'durationSeconds': 2520,
        'genres': <String>['Ambient & Lo-Fi'],
        'categories': <String>['AI Synthesized', 'Focus & Flow'],
        'tags': <String>['Carbon Drift', 'Neon Static', 'Velvet Sub'],
        'subtitle': 'Synthesized from your focus rhythm and tempo preferences.',
        'bpm': 128,
        'isFeatured': true,
        'isAiSynthesized': true,
        'playCount': 18500,
        'isLiked': false,
      },
      'recentlyPlayed': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'trk_recent_1',
          'title': 'Echoes of Andromeda',
          'artistId': 'art_2',
          'artistName': 'Sora & The Void',
          'audioUrl': '/api/v1/media/trk_recent_1/stream',
          'durationSeconds': 245,
          'genres': <String>['Ambient'],
          'isLiked': false,
        },
      ],
      'recommended': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'trk_rec_1',
          'title': 'Ethereal Drift',
          'artistId': 'art_3',
          'artistName': 'Aura 09',
          'audioUrl': '/api/v1/media/trk_rec_1/stream',
          'durationSeconds': 252,
          'genres': <String>['Glitch Ambient'],
          'recommendationReason': 'Matches Glitch Ambient',
          'isLiked': false,
        },
        <String, dynamic>{
          'id': 'trk_rec_2',
          'title': 'Tidal Pulse',
          'artistId': 'art_4',
          'artistName': 'Subliminal',
          'audioUrl': '/api/v1/media/trk_rec_2/stream',
          'durationSeconds': 340,
          'genres': <String>['Sub-Bass Deep'],
          'recommendationReason': 'Matches Sub-Bass Deep',
          'isLiked': false,
        },
      ],
      'trending': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'trk_trend_1',
          'title': 'Vector Horizon',
          'artistId': 'art_5',
          'artistName': 'Lyra Collective',
          'audioUrl': '/api/v1/media/trk_trend_1/stream',
          'durationSeconds': 228,
          'genres': <String>['Synthwave'],
          'playCount': 248000,
          'rank': 1,
          'isLiked': false,
        },
      ],
      'insight': <String, dynamic>{
        'title': 'Listening Profile Insight',
        'message':
            'Your feed is tuned around Ambient & Lo-Fi based on 1 recent play.',
      },
      'sections': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'featured',
          'title': 'Featured Session',
          'itemIds': <String>['trk_feat'],
        },
      ],
    },
  };
}

Widget _homeHarness({
  required HomeProvider homeProvider,
  required PlayerProvider playerProvider,
  required QueueProvider queueProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
      ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
    ],
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: HomeScreen(provider: homeProvider),
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) =>
            Scaffold(appBar: AppBar(), body: Text('ROUTE ${settings.name}')),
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
  group('HomeScreen Music Discovery & Player Integration', () {
    testWidgets(
      'renders Stitch sections, switches categories, plays featured session, and records history',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubHomeService();
        final home = HomeProvider(
          repository: HomeRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          home.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _homeHarness(
            homeProvider: home,
            playerProvider: player,
            queueProvider: queue,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cadence'), findsOneWidget);
        expect(find.text('Home Discovery'), findsOneWidget);
        expect(find.text('Hyperfocus Pulse 04'), findsOneWidget);
        expect(find.text('Recently Resonated'), findsOneWidget);
        expect(find.text('Echoes of Andromeda'), findsOneWidget);

        // Tap Listen Now on Featured Session -> updates PlayerProvider, QueueProvider & history.
        await tester.tap(find.text('Listen Now'));
        await tester.pumpAndSettle();

        expect(player.state.currentTrack?.id, 'trk_feat');
        expect(queue.queue.first.id, 'trk_feat');
        expect(service.recordedTrackIds, contains('trk_feat'));

        // Tap a category chip -> reloads backend feed with selected category.
        await tester.ensureVisible(find.text('Focus & Flow'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Focus & Flow'));
        await tester.pumpAndSettle();
        expect(service.fetchedCategories.last, 'Focus & Flow');
      },
    );

    testWidgets(
      'toggles like on trending track and supports Add to Queue via options sheet',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubHomeService(likeResult: true);
        final home = HomeProvider(
          repository: HomeRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          home.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _homeHarness(
            homeProvider: home,
            playerProvider: player,
            queueProvider: queue,
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Vector Horizon'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('Trending in AI Synthesis'), findsOneWidget);
        expect(find.text('Vector Horizon'), findsOneWidget);
        expect(find.text('248K'), findsOneWidget);

        // Toggle like heart on Vector Horizon.
        await tester.tap(find.byTooltip('Like track'));
        await tester.pumpAndSettle();
        expect(service.likedTrackIds, contains('trk_trend_1'));
        expect(find.byTooltip('Unlike track'), findsOneWidget);

        // Open track options sheet and append to queue.
        await tester.tap(find.byTooltip('Track options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add to Queue'));
        await tester.pumpAndSettle();
        expect(queue.queue.map((t) => t.id), contains('trk_trend_1'));
      },
    );

    testWidgets('shows error state with Retry and recovers on retry', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubHomeService(
        error: const NetworkException('Backend offline'),
      );
      final home = HomeProvider(repository: HomeRepository(service: service));
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        home.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _homeHarness(
          homeProvider: home,
          playerProvider: player,
          queueProvider: queue,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Backend offline'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);

      // Clear error and tap Retry.
      service.error = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Hyperfocus Pulse 04'), findsOneWidget);
    });

    testWidgets('navigates to Notifications route from header bell icon', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubHomeService();
      final home = HomeProvider(repository: HomeRepository(service: service));
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        home.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _homeHarness(
          homeProvider: home,
          playerProvider: player,
          queueProvider: queue,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('ROUTE ${RouteNames.notifications}'), findsOneWidget);
    });

    testWidgets('shows empty catalogue state when backend returns no tracks', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubHomeService(
        feedResponse: const <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'activeCategory': 'Late Night',
            'categories': <String>['All', 'Late Night'],
            'featured': null,
            'recentlyPlayed': <Object>[],
            'recommended': <Object>[],
            'trending': <Object>[],
            'sections': <Object>[],
          },
        },
      );
      final home = HomeProvider(repository: HomeRepository(service: service));
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        home.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _homeHarness(
          homeProvider: home,
          playerProvider: player,
          queueProvider: queue,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No tracks in All'), findsOneWidget);
      expect(find.text('Show All Tracks'), findsOneWidget);
    });
  });
}
