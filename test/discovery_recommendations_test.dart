import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/discovery/providers/discovery_provider.dart';
import 'package:cadence_ai/features/discovery/repositories/discovery_repository.dart';
import 'package:cadence_ai/features/discovery/screens/recommendations_screen.dart';
import 'package:cadence_ai/features/discovery/services/discovery_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubDiscoveryService extends DiscoveryService {
  _StubDiscoveryService({this.response, this.error});

  Map<String, dynamic>? response;
  Object? error;
  final List<String?> fetchedCategories = <String?>[];
  final List<String> recordedPlays = <String>[];
  final List<String> toggledLikes = <String>[];

  @override
  Future<Map<String, dynamic>> fetchRecommendations({
    String? category,
    String? mood,
    String? accessToken,
    int limit = 20,
  }) async {
    fetchedCategories.add(category);
    if (error != null) throw error!;
    return response ??
        <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'activeCategory': category ?? 'All',
            'categories': <String>['All', 'AI Curated', 'Late Night'],
            'favoriteGenres': <String>['Tape Lo-Fi'],
            'flowSummary': <String, dynamic>{
              'title': 'Tape Lo-Fi Flow Session',
              'moodLabel': 'Tape Lo-Fi',
              'averageBpm': 118,
              'totalDurationSeconds': 420,
              'trackCount': 2,
              'hasListeningHistory': true,
              'likedCount': 1,
            },
            'dailyArchetypes': <Map<String, dynamic>>[
              <String, dynamic>{
                'title': 'Late Night',
                'subtitle': 'Tape Lo-Fi',
                'category': 'Late Night',
                'badge': '118 BPM',
                'trackCount': 2,
              },
            ],
            'similarArtists': <Map<String, dynamic>>[
              <String, dynamic>{
                'artistId': 'art_2',
                'name': 'Static Reverie',
                'genre': 'Tape Lo-Fi',
                'reason': 'Because you like Tape Lo-Fi',
              },
            ],
            'recommendedAlbums': <Map<String, dynamic>>[
              <String, dynamic>{
                'albumId': 'alb_2',
                'title': 'Tape Horizons',
                'artistName': 'Static Reverie',
              },
            ],
            'recommendations': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'rec_1',
                'trackId': 'trk_lofi',
                'title': 'Analog Memories',
                'artistId': 'art_2',
                'artistName': 'Static Reverie',
                'albumId': 'alb_2',
                'albumTitle': 'Tape Horizons',
                'audioUrl': '/api/v1/media/trk_lofi/stream',
                'durationSeconds': 198,
                'bpm': 118,
                'genres': <String>['Tape Lo-Fi'],
                'isAiSynthesized': true,
                'reason': 'Because you like Tape Lo-Fi',
                'matchScore': 0.91,
              },
              <String, dynamic>{
                'id': 'rec_2',
                'trackId': 'trk_neon',
                'title': 'Vector Horizon',
                'artistId': 'art_3',
                'artistName': 'Lyra Collective',
                'audioUrl': '/api/v1/media/trk_neon/stream',
                'durationSeconds': 222,
                'genres': <String>['Synthwave'],
                'reason': 'Inspired by your recent plays',
                'matchScore': 0.84,
              },
            ],
          },
        };
  }

  @override
  Future<void> recordPlay({
    required String trackId,
    required String accessToken,
    int listenedSeconds = 30,
  }) async {
    recordedPlays.add(trackId);
  }

  @override
  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) async {
    toggledLikes.add(trackId);
    return true;
  }
}

Widget _discoveryHarness({
  required DiscoveryProvider discovery,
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
      home: RecommendationsScreen(provider: discovery),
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
  group('RecommendationsScreen Discovery Integration', () {
    testWidgets(
      'displays Stitch hero flow, preference explanations, filters categories, and plays tracks with play persistence',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubDiscoveryService();
        final discovery = DiscoveryProvider(
          repository: DiscoveryRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          discovery.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _discoveryHarness(discovery: discovery, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        expect(find.text('Personalized Recommendations'), findsOneWidget);
        expect(find.text('Tuned for: Tape Lo-Fi'), findsOneWidget);
        expect(find.text('Because you like Tape Lo-Fi'), findsWidgets);
        expect(find.text('Analog Memories'), findsWidgets);
        // Zero passive DB writes on initial load.
        expect(service.recordedPlays, isEmpty);
        expect(service.toggledLikes, isEmpty);

        // Start Recommended Flow -> queues all tracks, plays first, and records play.
        await tester.tap(find.text('Start Recommended Flow (7m)'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_lofi');
        expect(queue.queue, hasLength(2));
        expect(service.recordedPlays, contains('trk_lofi'));

        // Tap category filter chip -> fetches filtered category.
        await tester.tap(find.text('Late Night').first);
        await tester.pumpAndSettle();
        expect(service.fetchedCategories.last, 'Late Night');
      },
    );

    testWidgets(
      'connects cards to artist profile, album details, playlists, and persists explicit like toggle',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubDiscoveryService();
        final discovery = DiscoveryProvider(
          repository: DiscoveryRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          discovery.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _discoveryHarness(discovery: discovery, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        // Scroll to Recommended Albums and navigate to AlbumDetails.
        await tester.scrollUntilVisible(
          find.text('Tape Horizons'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Tape Horizons'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.albumDetails} alb_2'),
          findsOneWidget,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Scroll to Like button on RecommendationCard and persist explicit like.
        await tester.scrollUntilVisible(
          find.byTooltip('Like track').first,
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byTooltip('Like track').first);
        await tester.pumpAndSettle();
        expect(service.toggledLikes, contains('trk_lofi'));

        // Scroll to Similar Sonic Minds and navigate to ArtistProfile.
        await tester.scrollUntilVisible(
          find.text('View'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('View'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.artistProfile} art_2'),
          findsOneWidget,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Scroll to Playlist Discovery Card and navigate to Playlists.
        await tester.scrollUntilVisible(
          find.byTooltip('Open Playlists'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byTooltip('Open Playlists'));
        await tester.pumpAndSettle();
        expect(find.text('ROUTE ${RouteNames.playlists} '), findsOneWidget);
      },
    );

    testWidgets('shows error state with Retry and recovers cleanly', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubDiscoveryService(
        error: const NetworkException('Discovery API unavailable'),
      );
      final discovery = DiscoveryProvider(
        repository: DiscoveryRepository(service: service),
      );
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        discovery.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _discoveryHarness(discovery: discovery, player: player, queue: queue),
      );
      await tester.pumpAndSettle();

      expect(find.text('Discovery API unavailable'), findsOneWidget);
      service.error = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();

      expect(find.text('Analog Memories'), findsWidgets);
    });

    testWidgets('shows empty state when no recommendations match category', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubDiscoveryService(
        response: const <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'activeCategory': 'Chill',
            'categories': <String>['All', 'Chill'],
            'favoriteGenres': <String>[],
            'recommendations': <Object>[],
          },
        },
      );
      final discovery = DiscoveryProvider(
        repository: DiscoveryRepository(service: service),
      );
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        discovery.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _discoveryHarness(discovery: discovery, player: player, queue: queue),
      );
      await tester.pumpAndSettle();

      expect(find.text('No recommendations in All'), findsOneWidget);
      expect(find.text('Show All'), findsOneWidget);
    });
  });
}
