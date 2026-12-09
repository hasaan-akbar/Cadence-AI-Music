import 'package:cadence_ai/core/network/network_exceptions.dart';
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

  @override
  Future<Map<String, dynamic>> fetchRecommendations({
    String? category,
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
            'recommendations': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'rec_1',
                'trackId': 'trk_lofi',
                'title': 'Analog Memories',
                'artistId': 'art_2',
                'artistName': 'Static Reverie',
                'audioUrl': '/api/v1/media/trk_lofi/stream',
                'durationSeconds': 198,
                'genres': <String>['Tape Lo-Fi'],
                'reason': 'Because you like Tape Lo-Fi',
                'matchScore': 0.91,
              },
            ],
          },
        };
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
    ),
  );
}

void main() {
  group('RecommendationsScreen Discovery Integration', () {
    testWidgets(
      'displays personalized preference header, explanation badge, filters categories, and plays tracks',
      (tester) async {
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
        expect(find.text('Because you like Tape Lo-Fi'), findsOneWidget);
        expect(find.text('Analog Memories'), findsOneWidget);

        // Tap recommendation card -> plays via PlayerProvider and updates QueueProvider.
        await tester.tap(find.text('Analog Memories'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_lofi');
        expect(queue.queue.first.id, 'trk_lofi');

        // Tap category filter chip -> fetches filtered category.
        await tester.tap(find.text('Late Night'));
        await tester.pumpAndSettle();
        expect(service.fetchedCategories.last, 'Late Night');
      },
    );

    testWidgets('shows error state with Retry and recovers cleanly', (
      tester,
    ) async {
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

      expect(find.text('Analog Memories'), findsOneWidget);
    });

    testWidgets('shows empty state when no recommendations match category', (
      tester,
    ) async {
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
