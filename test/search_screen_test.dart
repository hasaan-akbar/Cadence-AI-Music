import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/search/providers/search_provider.dart';
import 'package:cadence_ai/features/search/repositories/search_repository.dart';
import 'package:cadence_ai/features/search/screens/search_screen.dart';
import 'package:cadence_ai/features/search/services/search_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubSearchService extends SearchService {
  _StubSearchService({this.searchError});

  Object? searchError;
  bool emptyResults = false;

  final List<
    ({
      String query,
      String type,
      List<String> types,
      String sort,
      String? genre,
      int? minBpm,
      int? maxBpm,
      int? tuningHz,
      bool aiOnly,
      bool losslessOnly,
      bool instrumentalOnly,
      List<String> moods,
      String timeline,
      bool save,
    })
  >
  searchCalls =
      <
        ({
          String query,
          String type,
          List<String> types,
          String sort,
          String? genre,
          int? minBpm,
          int? maxBpm,
          int? tuningHz,
          bool aiOnly,
          bool losslessOnly,
          bool instrumentalOnly,
          List<String> moods,
          String timeline,
          bool save,
        })
      >[];
  final List<String> deletedRecentIds = <String>[];
  int clearAllCalls = 0;

  @override
  Future<Map<String, dynamic>> fetchExplore({String? accessToken}) async {
    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'promptGenerators': <String>[
          'Cyberpunk',
          'Binaural Focus',
          'Melodic Techno',
        ],
        'availableGenres': <String>['Electronic', 'Synthwave', 'Lo-Fi'],
        'radarPrompts': <Map<String, dynamic>>[
          <String, dynamic>{
            'query': 'rainy coffee shop in Tokyo',
            'accent': 'primary',
          },
        ],
        'archetypes': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'neural_electronic',
            'tag': 'POPULAR ARCHETYPE',
            'title': 'Neural Electronic',
            'subtitle': 'Synthwave, glitch core, algorithmic techno.',
            'query': 'Electronic',
            'accent': 'primary',
            'layout': 'hero',
          },
          <String, dynamic>{
            'id': 'lofi_ambient',
            'tag': 'ALPHA FOCUS',
            'title': 'Lo-Fi & Ambient',
            'subtitle': 'Warm vinyl dust, muted Rhodes.',
            'query': 'Lo-Fi',
            'accent': 'tertiary',
            'layout': 'compact',
          },
        ],
        'recentSearches': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'srch_1',
            'query': 'Kaelen Vance',
            'category': 'all',
          },
          <String, dynamic>{
            'id': 'srch_2',
            'query': '432Hz Study Waves',
            'category': 'tracks',
          },
        ],
      },
    };
  }

  @override
  Future<Map<String, dynamic>> searchCatalog({
    required String query,
    String type = 'all',
    List<String> types = const <String>[],
    String sort = 'relevance',
    String? genre,
    int? minBpm,
    int? maxBpm,
    int? tuningHz,
    bool aiOnly = false,
    bool losslessOnly = false,
    bool instrumentalOnly = false,
    List<String> moods = const <String>[],
    String timeline = 'anytime',
    int page = 1,
    int limit = 20,
    String? accessToken,
    bool saveHistory = false,
  }) async {
    searchCalls.add((
      query: query,
      type: type,
      types: types,
      sort: sort,
      genre: genre,
      minBpm: minBpm,
      maxBpm: maxBpm,
      tuningHz: tuningHz,
      aiOnly: aiOnly,
      losslessOnly: losslessOnly,
      instrumentalOnly: instrumentalOnly,
      moods: moods,
      timeline: timeline,
      save: saveHistory,
    ));
    if (searchError != null) throw searchError!;
    if (emptyResults) {
      return <String, dynamic>{
        'success': true,
        'data': <String, dynamic>{
          'query': query,
          'type': type,
          'results': <Object>[],
          'suggestions': <String>[],
        },
      };
    }

    final all = <Map<String, dynamic>>[
      <String, dynamic>{
        'id': 'trk_1',
        'title': 'Midnight Synthwave',
        'subtitle': 'Kaelen Vance • Neon City',
        'type': 'track',
        'artistId': 'art_1',
        'artistName': 'Kaelen Vance',
        'audioUrl': '/api/v1/media/trk_1/stream',
        'durationSeconds': 230,
      },
      <String, dynamic>{
        'id': 'art_1',
        'title': 'Kaelen Vance',
        'subtitle': 'Synthwave • Electronic',
        'type': 'artist',
      },
      <String, dynamic>{
        'id': 'alb_1',
        'title': 'Synthwave Horizons',
        'subtitle': 'Kaelen Vance • 2026',
        'type': 'album',
      },
      <String, dynamic>{
        'id': 'pl_1',
        'title': 'Nocturnal Synthwave Mix',
        'subtitle': '12 tracks',
        'type': 'playlist',
      },
    ];

    final filtered = type == 'all'
        ? all
        : all
              .where(
                (item) => '${item['type']}s' == type || item['type'] == type,
              )
              .toList();

    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'query': query,
        'type': type,
        'results': filtered,
        'suggestions': <String>['Cyberpunk', 'Midnight Synthwave'],
      },
    };
  }

  @override
  Future<void> deleteRecentSearch({
    required String searchId,
    required String accessToken,
  }) async {
    deletedRecentIds.add(searchId);
  }

  @override
  Future<void> clearRecentSearches({required String accessToken}) async {
    clearAllCalls++;
  }
}

Widget _searchHarness({
  required SearchProvider search,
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
      home: SearchScreen(provider: search),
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
  group('SearchScreen Explore, Debounced Search & Navigation', () {
    testWidgets(
      'renders Stitch Explore sections and supports individual remove + Clear All recent searches',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubSearchService();
        final search = SearchProvider(
          repository: SearchRepository(service: service),
          readAccessToken: () async => 'jwt.token',
          debounceDuration: const Duration(milliseconds: 50),
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          search.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _searchHarness(search: search, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        expect(find.text('AI PROMPT GENERATORS'), findsOneWidget);
        expect(find.text('Cyberpunk'), findsOneWidget);
        expect(find.text('Recent Searches'), findsOneWidget);
        expect(find.text('Kaelen Vance'), findsOneWidget);
        expect(find.text('AI Sound Radar'), findsOneWidget);
        expect(find.text('Sound Archetypes'), findsOneWidget);
        expect(find.text('Neural Electronic'), findsOneWidget);

        // Remove individual recent search item.
        await tester.tap(find.byTooltip('Remove search').first);
        await tester.pumpAndSettle();
        expect(service.deletedRecentIds, contains('srch_1'));
        expect(find.text('Kaelen Vance'), findsNothing);

        // Clear all remaining recent searches.
        await tester.tap(find.text('Clear All'));
        await tester.pumpAndSettle();
        expect(service.clearAllCalls, 1);
        expect(
          find.text('Your recent searches will appear here.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'debounces typed queries, filters by category, plays track result, and navigates to Artist details',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubSearchService();
        final search = SearchProvider(
          repository: SearchRepository(service: service),
          readAccessToken: () async => 'jwt.token',
          debounceDuration: const Duration(milliseconds: 100),
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          search.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _searchHarness(search: search, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        // Type rapidly: debounce should coalesce into a single backend search.
        await tester.enterText(find.byType(TextField), 'Syn');
        await tester.pump(const Duration(milliseconds: 30));
        await tester.enterText(find.byType(TextField), 'Synthwave');
        expect(service.searchCalls, isEmpty);

        await tester.pump(const Duration(milliseconds: 120));
        await tester.pumpAndSettle();

        expect(service.searchCalls, hasLength(1));
        expect(service.searchCalls.single.query, 'Synthwave');
        expect(find.text('Midnight Synthwave'), findsWidgets);
        expect(find.text('Kaelen Vance'), findsOneWidget);

        // Tap track result -> starts playback in PlayerProvider and updates QueueProvider.
        await tester.tap(find.text('TRACK • Kaelen Vance • Neon City'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_1');
        expect(queue.queue.first.id, 'trk_1');

        // Filter by Artists only and navigate to artist profile.
        await tester.tap(find.text('Artists'));
        await tester.pumpAndSettle();
        expect(service.searchCalls.last.type, 'artists');
        expect(find.text('Kaelen Vance'), findsOneWidget);

        await tester.tap(find.text('Kaelen Vance'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.artistProfile} art_1'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'handles search error + Retry and empty results state cleanly',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubSearchService(
          searchError: const NetworkException('Search service offline'),
        );
        final search = SearchProvider(
          repository: SearchRepository(service: service),
          debounceDuration: const Duration(milliseconds: 20),
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          search.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _searchHarness(search: search, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        // Tap Cyberpunk prompt tag -> triggers immediate search -> error state.
        await tester.tap(find.text('Cyberpunk'));
        await tester.pumpAndSettle();
        expect(find.text('Search service offline'), findsOneWidget);

        // Clear error + return empty results -> tap Retry -> shows empty state.
        service.searchError = null;
        service.emptyResults = true;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('No results for "Cyberpunk"'), findsOneWidget);
      },
    );

    testWidgets(
      'opens Filter & Refine Flow from tune trigger, supports cancel, clear, and applies calibration filters to backend without saving history',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubSearchService();
        final search = SearchProvider(
          repository: SearchRepository(service: service),
          readAccessToken: () async => 'jwt.token',
          debounceDuration: const Duration(milliseconds: 50),
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          search.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _searchHarness(search: search, player: player, queue: queue),
        );
        await tester.pumpAndSettle();

        // 1. Open Filter & Refine Flow, select a filter, then Cancel (Close) -> no search executed.
        await tester.tap(find.byTooltip('Search filters'));
        await tester.pumpAndSettle();
        expect(find.text('Filter & Refine Flow'), findsOneWidget);
        expect(find.text('Content Types'), findsOneWidget);
        expect(find.text('Acoustic Calibration'), findsOneWidget);

        await tester.tap(find.text('Tracks'));
        await tester.pumpAndSettle();
        expect(find.text('1 Selected'), findsOneWidget);

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(service.searchCalls, isEmpty);
        expect(search.filters.totalActiveCount, 0);

        // 2. Re-open, select multi-type + 432Hz + AI + Hi-Res + Mood + This Year + Most Popular.
        await tester.tap(find.byTooltip('Search filters'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Tracks'));
        await tester.tap(find.text('AI Stems'));
        await tester.pumpAndSettle();
        expect(find.text('2 Selected'), findsOneWidget);

        // Test Clear resets draft filters cleanly.
        await tester.tap(find.text('Clear'));
        await tester.pumpAndSettle();
        expect(find.text('All'), findsWidgets);

        // Now apply real calibration selections across sections.
        await tester.tap(find.text('Tracks'));
        await tester.tap(find.text('AI Stems'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('432 Hz'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('432 Hz'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('AI-Generated Syntheses'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('AI-Generated Syntheses'));
        await tester.tap(find.text('Lossless 24-bit / 96kHz Only'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Dark / Gritty'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('Dark / Gritty'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Most Popular'),
          250,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.tap(find.text('This Year'));
        await tester.tap(find.text('Most Popular'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Apply Calibration'));
        await tester.pumpAndSettle();

        // Verify actual backend search call parameters & no history write (`save=false`).
        expect(service.searchCalls, hasLength(1));
        final call = service.searchCalls.single;
        expect(call.types, containsAll(<String>['track', 'ai_stems']));
        expect(call.tuningHz, 432);
        expect(call.aiOnly, isTrue);
        expect(call.losslessOnly, isTrue);
        expect(call.moods, contains('Dark / Gritty'));
        expect(call.timeline, 'this_year');
        expect(call.sort, 'popular');
        expect(call.save, isFalse);

        // Active calibration chips rendered on SearchScreen.
        expect(find.text('432 Hz'), findsOneWidget);
        expect(find.text('AI Only'), findsOneWidget);
        expect(find.text('Hi-Res'), findsOneWidget);
        expect(find.text('Dark / Gritty'), findsOneWidget);
        expect(find.text('Era: This Year'), findsOneWidget);
        expect(find.text('Sort: Most Popular'), findsOneWidget);

        // Reset filters returns cleanly to Explore view.
        await tester.tap(find.text('Reset Filters'));
        await tester.pumpAndSettle();
        expect(find.text('Sound Archetypes'), findsOneWidget);

        // Scroll to See All on Sound Archetypes and verify route navigation.
        await tester.scrollUntilVisible(
          find.text('See All'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('See All'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.soundArchetypes} '),
          findsOneWidget,
        );
      },
    );
  });
}
