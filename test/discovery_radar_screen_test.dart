import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/discovery/providers/discovery_radar_provider.dart';
import 'package:cadence_ai/features/discovery/repositories/discovery_repository.dart';
import 'package:cadence_ai/features/discovery/screens/discovery_radar_screen.dart';
import 'package:cadence_ai/features/discovery/services/discovery_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubRadarDiscoveryService extends DiscoveryService {
  _StubRadarDiscoveryService({this.response, this.error});

  Map<String, dynamic>? response;
  Object? error;
  final List<String> fetchedModes = <String>[];
  final List<String?> fetchedClusters = <String?>[];
  final List<List<String>> savedGenreUpdates = <List<String>>[];
  final List<String> recordedPlays = <String>[];
  final List<String> toggledLikes = <String>[];

  @override
  Future<Map<String, dynamic>> fetchRadar({
    String mode = 'radar_feed',
    String? cluster,
    int? minBpm,
    int? maxBpm,
    String? accessToken,
    int limit = 16,
  }) async {
    fetchedModes.add(mode);
    fetchedClusters.add(cluster);
    if (error != null) throw error!;
    return response ??
        <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'mode': mode,
            'availableModes': <Map<String, dynamic>>[
              <String, dynamic>{'id': 'radar_feed', 'label': 'Radar Feed'},
              <String, dynamic>{'id': 'acoustic_map', 'label': 'Acoustic Map'},
              <String, dynamic>{
                'id': 'emerging_syntheses',
                'label': 'Emerging Syntheses',
              },
              <String, dynamic>{
                'id': 'global_frequencies',
                'label': 'Global Frequencies',
              },
            ],
            'activeCluster': cluster,
            'dataSource': 'catalog',
            'isPersonalized': true,
            'favoriteGenres': <String>['Tape Lo-Fi'],
            'preferredLanguage': 'en',
            'availableGenres': <String>[
              'Tape Lo-Fi',
              'Synthwave',
              'Ambient Drone',
            ],
            'appliedFilters': <String, dynamic>{
              'minBpm': minBpm,
              'maxBpm': maxBpm,
            },
            'telemetry': <String, dynamic>{
              'catalogTrackCount': 3,
              'clusterCount': 2,
              'matchedPreferenceCount': 1,
              'aiSynthesizedCount': 2,
              'calibrationLabel': 'Preference Tuned',
            },
            'featuredDrop': <String, dynamic>{
              'trackId': 'trk_lofi',
              'title': 'Analog Memories',
              'artistId': 'art_1',
              'artistName': 'Static Reverie',
              'albumId': 'alb_1',
              'albumTitle': 'Tape Horizons',
              'audioUrl': '/api/v1/media/trk_lofi/stream',
              'durationSeconds': 198,
              'genres': <String>['Tape Lo-Fi'],
              'categories': <String>['Late Night'],
              'bpm': 84,
              'isAiSynthesized': true,
              'isLiked': false,
              'playCount': 4200,
              'matchLabel': 'Preference Match',
              'reason': 'Because you like Tape Lo-Fi',
              'headline': 'Analog Memories',
              'eyebrow': 'LATE NIGHT • TAPE LO-FI',
              'summary': 'Selected from your Tape Lo-Fi preference.',
            },
            'topology': <String, dynamic>{
              'nodes': <Map<String, dynamic>>[
                <String, dynamic>{
                  'id': 'cluster_tape_lo_fi',
                  'label': 'Tape Lo-Fi',
                  'trackCount': 2,
                  'isPreferred': true,
                  'affinityBand': 'core',
                  'angleDegrees': 210.0,
                  'radiusRatio': 0.34,
                  'accent': 'primary',
                  'iconKey': 'waves',
                  'reason': 'In your favorite genres',
                  'averageBpm': 84,
                  'sampleTrackIds': <String>['trk_lofi'],
                },
                <String, dynamic>{
                  'id': 'cluster_synthwave',
                  'label': 'Synthwave',
                  'trackCount': 1,
                  'isPreferred': false,
                  'affinityBand': 'outer',
                  'angleDegrees': 30.0,
                  'radiusRatio': 0.76,
                  'accent': 'secondary',
                  'iconKey': 'terminal',
                  'reason': 'Unexplored catalog cluster',
                  'averageBpm': 128,
                  'sampleTrackIds': <String>['trk_synth'],
                },
              ],
              'edges': <Map<String, dynamic>>[
                <String, dynamic>{
                  'fromId': 'cluster_tape_lo_fi',
                  'toId': 'cluster_synthwave',
                  'weight': 0.6,
                  'dashed': true,
                },
              ],
            },
            'creators': <Map<String, dynamic>>[
              <String, dynamic>{
                'artistId': 'art_1',
                'name': 'Static Reverie',
                'primaryGenre': 'Tape Lo-Fi',
                'bio': 'Warm cassette tape loops and modular acoustics.',
                'trackCount': 2,
                'totalPlays': 4200,
                'isAiCreator': true,
                'matchReason': 'Because you like Tape Lo-Fi',
                'topTrack': <String, dynamic>{
                  'id': 'trk_lofi',
                  'title': 'Analog Memories',
                  'artistId': 'art_1',
                  'artistName': 'Static Reverie',
                  'audioUrl': '/api/v1/media/trk_lofi/stream',
                  'durationSeconds': 198,
                },
              },
            ],
            'quickBites': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'radar_trk_lofi',
                'trackId': 'trk_lofi',
                'title': 'Analog Memories',
                'artistId': 'art_1',
                'artistName': 'Static Reverie',
                'audioUrl': '/api/v1/media/trk_lofi/stream',
                'durationSeconds': 198,
                'genres': <String>['Tape Lo-Fi'],
                'bpm': 84,
                'isAiSynthesized': true,
                'isLiked': false,
                'reason': 'Because you like Tape Lo-Fi',
                'matchScore': 0.91,
              },
              <String, dynamic>{
                'id': 'radar_trk_synth',
                'trackId': 'trk_synth',
                'title': 'Vector Horizon',
                'artistId': 'art_2',
                'artistName': 'Lyra Collective',
                'audioUrl': '/api/v1/media/trk_synth/stream',
                'durationSeconds': 230,
                'genres': <String>['Synthwave'],
                'bpm': 128,
                'isAiSynthesized': true,
                'isLiked': false,
                'reason': 'Explore Synthwave',
                'matchScore': 0.78,
              },
            ],
            'samplePrompts': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'sample_lofi_cinematic',
                'category': 'Lo-Fi Cinematic',
                'prompt': 'Rain in Neo-Shinjuku 1997 with warm Rhodes',
                'bpmHint': 78,
                'keyHint': 'Dm',
                'accent': 'primary',
                'source': 'editorial_sample',
                'isDemoSample': true,
              },
            ],
          },
        };
  }

  @override
  Future<Map<String, dynamic>> updateFavoriteGenres({
    required List<String> favoriteGenres,
    required String accessToken,
  }) async {
    savedGenreUpdates.add(List<String>.of(favoriteGenres));
    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{'favoriteGenres': favoriteGenres},
    };
  }

  @override
  Future<void> recordRadarPlay({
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

Widget _radarHarness({
  required DiscoveryRadarProvider radar,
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
      home: DiscoveryRadarScreen(provider: radar),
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
  group('DiscoveryRadarScreen End-to-End Widget & Provider Tests', () {
    testWidgets(
      'renders catalog telemetry, radar topology, quick listen playback, like persistence, and separated sample prompts',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubRadarDiscoveryService();
        final radar = DiscoveryRadarProvider(
          repository: DiscoveryRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          radar.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _radarHarness(radar: radar, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        // Honest telemetry & header rendered (zero fake stats or passive writes).
        expect(find.text('Discovery Radar'), findsOneWidget);
        expect(find.text('3 CATALOG TRACKS • 2 CLUSTERS'), findsOneWidget);
        expect(find.text('PREFERENCE MATCH'), findsOneWidget);
        expect(find.text('Analog Memories'), findsWidgets);
        expect(service.recordedPlays, isEmpty);
        expect(service.toggledLikes, isEmpty);

        // Quick Listen starts playback, loads queue, and persists play history.
        await tester.tap(find.text('Quick Listen'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_lofi');
        expect(queue.queue, hasLength(2));
        expect(service.recordedPlays, contains('trk_lofi'));

        // Save button toggles like and persists to backend.
        await tester.tap(find.byTooltip('Save to Liked Songs'));
        await tester.pumpAndSettle();
        expect(service.toggledLikes, contains('trk_lofi'));
        ScaffoldMessenger.of(
          tester.element(find.byType(DiscoveryRadarScreen)),
        ).hideCurrentSnackBar();
        await tester.pumpAndSettle();

        // Mode switcher updates radar mode via backend endpoint.
        await tester.tap(find.text('Acoustic Map'));
        await tester.pumpAndSettle();
        expect(service.fetchedModes.last, 'acoustic_map');

        // Tap Synthwave topology node and tap Explore Cluster.
        await tester.tap(
          find.byKey(const ValueKey<String>('radar_node_cluster_synthwave')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Synthwave • 1 track linked'), findsOneWidget);

        await tester.ensureVisible(find.text('Explore Cluster'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Explore Cluster'));
        await tester.pumpAndSettle();
        expect(service.fetchedClusters.last, 'Synthwave');

        // Scroll to clearly separated Sample Prompts section and Remix in Studio.
        await tester.scrollUntilVisible(
          find.text('Remix in Studio'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Remix in Studio'));
        await tester.pumpAndSettle();
        expect(find.text('Studio Prompt Recipes'), findsOneWidget);
        expect(find.text('SAMPLE'), findsOneWidget);
        await tester.tap(find.text('Remix in Studio'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'ROUTE ${RouteNames.acousticPrompt} '
            'Rain in Neo-Shinjuku 1997 with warm Rhodes',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'persists user favorite genre preferences from Acoustic Filters sheet and recalibrates radar',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubRadarDiscoveryService();
        final radar = DiscoveryRadarProvider(
          repository: DiscoveryRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          radar.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _radarHarness(radar: radar, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Acoustic Filters'));
        await tester.pumpAndSettle();
        expect(find.text('Acoustic Filters & Taste'), findsOneWidget);

        // Select Synthwave genre chip and apply.
        await tester.tap(find.widgetWithText(FilterChip, 'Synthwave'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Apply & Recalibrate'));
        await tester.pumpAndSettle();

        expect(service.savedGenreUpdates, hasLength(1));
        expect(
          service.savedGenreUpdates.first,
          containsAll(<String>['Tape Lo-Fi', 'Synthwave']),
        );
        expect(service.fetchedModes.length, greaterThanOrEqualTo(2));
      },
    );

    testWidgets(
      'displays error recovery on network failure and handles unauthorized expired session',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubRadarDiscoveryService(
          error: const UnauthorizedNetworkException('Session expired'),
        );
        final radar = DiscoveryRadarProvider(
          repository: DiscoveryRepository(service: service),
          readAccessToken: () async => 'expired.jwt',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          radar.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _radarHarness(radar: radar, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Your session expired'), findsOneWidget);

        // Retry navigates to Sign In when session is expired.
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('ROUTE ${RouteNames.signIn} '), findsOneWidget);
      },
    );

    testWidgets('shows honest empty state when no catalog tracks exist', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubRadarDiscoveryService(
        response: const <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'mode': 'radar_feed',
            'dataSource': 'catalog',
            'isPersonalized': false,
            'favoriteGenres': <String>[],
            'telemetry': <String, dynamic>{
              'catalogTrackCount': 0,
              'clusterCount': 0,
              'matchedPreferenceCount': 0,
              'aiSynthesizedCount': 0,
              'calibrationLabel': 'Catalog Live',
            },
            'featuredDrop': null,
            'topology': <String, dynamic>{
              'nodes': <Object>[],
              'edges': <Object>[],
            },
            'creators': <Object>[],
            'quickBites': <Object>[],
            'samplePrompts': <Object>[],
          },
        },
      );
      final radar = DiscoveryRadarProvider(
        repository: DiscoveryRepository(service: service),
      );
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        radar.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _radarHarness(radar: radar, player: player, queue: queue),
      );
      await tester.pumpAndSettle();

      expect(find.text('No catalog tracks on your radar yet'), findsOneWidget);
      expect(find.text('Refresh Radar'), findsOneWidget);
    });
  });
}
