import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/discovery/providers/discovery_provider.dart';
import 'package:cadence_ai/features/discovery/repositories/discovery_repository.dart';
import 'package:cadence_ai/features/discovery/screens/sound_archetypes_screen.dart';
import 'package:cadence_ai/features/discovery/services/discovery_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubArchetypesService extends DiscoveryService {
  _StubArchetypesService({this.response, this.error});

  Map<String, dynamic>? response;
  Object? error;
  final List<String?> fetchedTags = <String?>[];
  final List<List<String>> savedFavoriteGenres = <List<String>>[];
  final List<String> recordedPlays = <String>[];

  @override
  Future<Map<String, dynamic>> fetchArchetypes({
    String? tag,
    String? accessToken,
    int limit = 12,
  }) async {
    fetchedTags.add(tag);
    if (error != null) throw error!;
    return response ??
        <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'activeTag': tag ?? 'All',
            'availableTags': <String>[
              'All',
              'Synthwave',
              'Binaural Focus',
              'Lo-Fi',
              'Acoustic Soul',
            ],
            'dataSource': 'catalog',
            'isPersonalized': true,
            'favoriteGenres': <String>['Synthwave', 'Indie Folk'],
            'selectedArchetypeIds': <String>['synthwave'],
            'totalCatalogTracks': 2,
            'equilibrium': <String, dynamic>{
              'selectedCount': 1,
              'matchedTrackCount': 1,
              'averageBpm': 124,
              'minBpm': 124,
              'maxBpm': 124,
              'aiSynthesizedRatio': 1.0,
              'catalogCoverageRatio': 0.5,
            },
            'archetypes': <Map<String, dynamic>>[
              <String, dynamic>{
                'id': 'synthwave',
                'name': 'Synthwave',
                'archetypeTitle': 'Nocturnal Architect',
                'genreKey': 'Synthwave',
                'eyebrow': 'SYNAPTIC PROFILE',
                'description':
                    'Midnight analog arpeggios and shimmering synth pads.',
                'tags': <String>['Synthwave', 'Late Night'],
                'accent': 'primary',
                'iconKey': 'waves',
                'isSelected': true,
                'trackCount': 1,
                'aiTrackCount': 1,
                'matchReason': 'Saved in your taste preferences',
                'averageBpm': 124,
                'previewTracks': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 'trk_synth',
                    'title': 'Midnight Resonance',
                    'artistId': 'art_1',
                    'artistName': 'Kaelen Vance',
                    'audioUrl': '/api/v1/media/trk_synth/stream',
                    'durationSeconds': 252,
                  },
                ],
              },
              <String, dynamic>{
                'id': 'lofi_ambient',
                'name': 'Lo-Fi & Ambient',
                'archetypeTitle': 'Atmospheric Drift',
                'genreKey': 'Tape Lo-Fi',
                'eyebrow': 'ANALOG WARMTH',
                'description': 'Warm tape saturation and muted Rhodes keys.',
                'tags': <String>['Lo-Fi', 'Tape Lo-Fi'],
                'accent': 'tertiary',
                'iconKey': 'spa',
                'isSelected': false,
                'trackCount': 1,
                'aiTrackCount': 0,
                'matchReason': '1 catalog track ready to explore',
                'averageBpm': 84,
                'previewTracks': <Map<String, dynamic>>[
                  <String, dynamic>{
                    'id': 'trk_lofi',
                    'title': 'Analog Memories',
                    'artistId': 'art_2',
                    'artistName': 'Static Reverie',
                    'audioUrl': '/api/v1/media/trk_lofi/stream',
                    'durationSeconds': 198,
                  },
                ],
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
    savedFavoriteGenres.add(List<String>.of(favoriteGenres));
    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{'favoriteGenres': favoriteGenres},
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
}

Widget _archetypesHarness({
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
      home: SoundArchetypesScreen(provider: discovery),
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
  group('SoundArchetypesScreen Discovery Integration', () {
    testWidgets(
      'displays documented archetypes, plays archetype mix, filters tags, and persists merged preferences',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubArchetypesService();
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
          _archetypesHarness(
            discovery: discovery,
            player: player,
            queue: queue,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sound Archetypes'), findsOneWidget);
        expect(find.text('Nocturnal Architect'), findsWidgets);
        expect(find.text('1 ARCHETYPES SELECTED'), findsOneWidget);
        expect(service.recordedPlays, isEmpty);
        expect(service.savedFavoriteGenres, isEmpty);

        // Play Archetype Mix queues preview tracks and records play.
        await tester.tap(find.text('Play Archetype Mix'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_synth');
        expect(queue.queue, hasLength(1));
        expect(service.recordedPlays, contains('trk_synth'));

        // Select second archetype (Lo-Fi & Ambient) and save preferences.
        await tester.scrollUntilVisible(
          find.byTooltip('Select Lo-Fi & Ambient archetype'),
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.byTooltip('Select Lo-Fi & Ambient archetype'));
        await tester.pumpAndSettle();
        expect(discovery.hasUnsavedArchetypeChanges, isTrue);

        await tester.scrollUntilVisible(
          find.text('Save Archetype Preferences'),
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Save Archetype Preferences'));
        await tester.pumpAndSettle();

        // Preserves unrelated existing genre ("Indie Folk") + selected archetypes.
        expect(service.savedFavoriteGenres, hasLength(1));
        expect(
          service.savedFavoriteGenres.first,
          containsAll(<String>['Indie Folk', 'Synthwave', 'Tape Lo-Fi']),
        );

        // Open Discovery Radar shortcut navigates cleanly.
        await tester.scrollUntilVisible(
          find.text('Explore in Sonic Discovery Radar'),
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Explore in Sonic Discovery Radar'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.discoveryRadar} '),
          findsOneWidget,
        );
      },
    );

    testWidgets('handles expired session cleanly and routes Retry to Sign In', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubArchetypesService(
        error: const UnauthorizedNetworkException('Expired token'),
      );
      final discovery = DiscoveryProvider(
        repository: DiscoveryRepository(service: service),
        readAccessToken: () async => 'expired.jwt',
      );
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        discovery.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _archetypesHarness(discovery: discovery, player: player, queue: queue),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Your session expired'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('ROUTE ${RouteNames.signIn} '), findsOneWidget);
    });

    testWidgets('shows empty state when filtered tag returns zero archetypes', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubArchetypesService(
        response: const <String, dynamic>{
          'success': true,
          'data': <String, dynamic>{
            'activeTag': 'Acoustic Soul',
            'availableTags': <String>['All', 'Acoustic Soul'],
            'favoriteGenres': <String>[],
            'selectedArchetypeIds': <String>[],
            'totalCatalogTracks': 0,
            'archetypes': <Object>[],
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
        _archetypesHarness(discovery: discovery, player: player, queue: queue),
      );
      await tester.pumpAndSettle();

      expect(find.text('No sound archetypes match "All"'), findsOneWidget);
      expect(find.text('Show All Archetypes'), findsOneWidget);
    });
  });
}
