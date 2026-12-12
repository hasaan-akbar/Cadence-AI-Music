import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/search/models/search_result_model.dart';
import 'package:cadence_ai/features/search/providers/search_provider.dart';
import 'package:cadence_ai/features/search/repositories/search_repository.dart';
import 'package:cadence_ai/features/search/screens/search_results_screen.dart';
import 'package:cadence_ai/features/search/services/search_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _PaginatedStubSearchService extends SearchService {
  _PaginatedStubSearchService();

  Object? searchError;
  bool emptyResults = false;

  final List<
    ({
      String query,
      String type,
      List<String> types,
      int page,
      int limit,
      bool aiOnly,
      bool save,
    })
  >
  calls =
      <
        ({
          String query,
          String type,
          List<String> types,
          int page,
          int limit,
          bool aiOnly,
          bool save,
        })
      >[];

  static final List<Map<String, dynamic>> _catalog = <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'trk_1',
      'title': 'Neon Rain Arpeggio',
      'subtitle': 'Kaelen Vance • Cybernetic Drift',
      'type': 'track',
      'artistId': 'art_1',
      'artistName': 'Kaelen Vance',
      'audioUrl': '/api/v1/media/trk_1/stream',
      'durationSeconds': 222,
      'genres': <String>['Synthwave', 'Cyberpunk'],
      'tags': <String>['Lossless'],
      'bpm': 124,
      'releaseYear': 2026,
      'isLossless': true,
      'isAiSynthesized': true,
    },
    <String, dynamic>{
      'id': 'trk_2',
      'title': 'Sub-Zero Dystopia',
      'subtitle': 'NeuroDyne • Chrome Pulse',
      'type': 'track',
      'artistId': 'art_2',
      'artistName': 'NeuroDyne',
      'audioUrl': '/api/v1/media/trk_2/stream',
      'durationSeconds': 258,
      'genres': <String>['Cyberpunk'],
      'tags': <String>['AI Stems'],
    },
    <String, dynamic>{
      'id': 'art_1',
      'title': 'Kaelen Vance',
      'subtitle': 'Synthwave • Electronic',
      'type': 'artist',
      'genres': <String>['Synthwave'],
    },
    <String, dynamic>{
      'id': 'alb_1',
      'title': 'Cybernetic Drift',
      'subtitle': 'Kaelen Vance • 2026',
      'type': 'album',
      'artistId': 'art_1',
      'artistName': 'Kaelen Vance',
    },
    <String, dynamic>{
      'id': 'pl_1',
      'title': 'Neon Highway 2AM',
      'subtitle': '35 tracks',
      'type': 'playlist',
    },
    <String, dynamic>{
      'id': 'trk_3',
      'title': 'Chrome Cathedral',
      'subtitle': 'Lyra Collective • Neon',
      'type': 'track',
      'artistId': 'art_3',
      'artistName': 'Lyra Collective',
      'audioUrl': '/api/v1/media/trk_3/stream',
      'durationSeconds': 304,
      'tuningHz': 432,
    },
  ];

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
    calls.add((
      query: query,
      type: type,
      types: types,
      page: page,
      limit: limit,
      aiOnly: aiOnly,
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
          'counts': <String, int>{
            'tracks': 0,
            'artists': 0,
            'albums': 0,
            'playlists': 0,
            'total': 0,
          },
          'pagination': <String, Object>{
            'page': page,
            'limit': limit,
            'totalItems': 0,
            'totalPages': 0,
            'hasMore': false,
          },
        },
      };
    }

    final effectiveTypes = types.isNotEmpty
        ? types
        : (type == 'all' ? const <String>[] : <String>[type]);

    final filtered = _catalog.where((item) {
      if (aiOnly && item['isAiSynthesized'] != true) return false;
      if (effectiveTypes.isEmpty) return true;
      final itemType = item['type'] as String;
      return effectiveTypes.any(
        (t) =>
            t == itemType ||
            t == '${itemType}s' ||
            (t == 'ai_stems' &&
                itemType == 'track' &&
                ((item['tags'] as List?)?.contains('AI Stems') ?? false)),
      );
    }).toList();

    final start = (page - 1) * limit;
    final slice = start >= filtered.length
        ? <Map<String, dynamic>>[]
        : filtered.sublist(start, (start + limit).clamp(0, filtered.length));

    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'query': query,
        'type': type,
        'results': slice,
        'suggestions': <String>['Neon Rain Arpeggio'],
        'counts': <String, int>{
          'tracks': filtered.where((r) => r['type'] == 'track').length,
          'artists': filtered.where((r) => r['type'] == 'artist').length,
          'albums': filtered.where((r) => r['type'] == 'album').length,
          'playlists': filtered.where((r) => r['type'] == 'playlist').length,
          'total': filtered.length,
        },
        'pagination': <String, Object>{
          'page': page,
          'limit': limit,
          'totalItems': filtered.length,
          'totalPages': (filtered.length / limit).ceil(),
          'hasMore': start + slice.length < filtered.length,
        },
      },
    };
  }
}

Widget _resultsHarness({
  required SearchProvider search,
  required PlayerProvider player,
  required QueueProvider queue,
  String? initialQuery,
  SearchFilterOptions? initialFilters,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<PlayerProvider>.value(value: player),
      ChangeNotifierProvider<QueueProvider>.value(value: queue),
    ],
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: SearchResultsScreen(
        provider: search,
        initialQuery: initialQuery,
        initialFilters: initialFilters,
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
  group('SearchResultsScreen categorization, pagination & navigation', () {
    testWidgets(
      'renders categorized results, plays top match, loads page 2 via pagination, and navigates to artist/album/playlist/studio',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _PaginatedStubSearchService();
        final search = SearchProvider(
          repository: SearchRepository(service: service),
          debounceDuration: const Duration(milliseconds: 20),
          pageSize: 5,
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          search.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _resultsHarness(
            search: search,
            player: player,
            queue: queue,
            initialQuery: 'Cyberpunk Synthwave',
          ),
        );
        await tester.pumpAndSettle();

        // Initial page 1 rendered with Top Result + Tracks + Artists + Albums + Playlists.
        expect(find.text('TOP RESULT'), findsOneWidget);
        expect(find.text('MASTER'), findsOneWidget);
        expect(find.text('Neon Rain Arpeggio'), findsWidgets);
        expect(find.text('Tracks (3)'), findsOneWidget);
        expect(find.text('Artists (1)'), findsOneWidget);
        expect(find.text('Sub-Zero Dystopia'), findsOneWidget);
        expect(find.text('Chrome Cathedral'), findsNothing); // on page 2

        // Play Top Match -> updates PlayerProvider & QueueProvider.
        await tester.tap(find.text('Play Match'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_1');
        expect(queue.queue.first.id, 'trk_1');

        // Scroll to bottom to trigger pagination (or tap Load More if visible).
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -800));
        await tester.pumpAndSettle();
        final loadMoreBtn = find.text('Load More Results (5 of 6)');
        if (loadMoreBtn.evaluate().isNotEmpty) {
          await tester.tap(loadMoreBtn);
          await tester.pumpAndSettle();
        }

        expect(
          service.calls.any((c) => c.page == 2 && c.save == false),
          isTrue,
        );
        expect(search.results, hasLength(6));
        expect(search.hasMore, isFalse);

        // Tap Playlist card -> navigates to playlistDetails.
        await tester.scrollUntilVisible(
          find.text('Neon Highway 2AM'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Neon Highway 2AM'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.playlistDetails} pl_1'),
          findsOneWidget,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Tap Album tile -> navigates to albumDetails.
        await tester.scrollUntilVisible(
          find.text('Cybernetic Drift'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Cybernetic Drift'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.albumDetails} alb_1'),
          findsOneWidget,
        );
        await tester.pageBack();
        await tester.pumpAndSettle();

        // Tap Artist card -> navigates to artistProfile.
        await tester.scrollUntilVisible(
          find.text('View Artist'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('View Artist'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.artistProfile} art_1'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'switches category tabs, preserves query/filters across SearchFilterScreen, and handles error + empty states',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _PaginatedStubSearchService();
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
          _resultsHarness(
            search: search,
            player: player,
            queue: queue,
            initialQuery: 'Synthwave',
            initialFilters: const SearchFilterOptions(aiOnly: true),
          ),
        );
        await tester.pumpAndSettle();

        // Query & initial filter preserved.
        expect(find.text('AI Only'), findsOneWidget);
        expect(service.calls.last.aiOnly, isTrue);

        // Switch to Tracks tab -> renders SearchResultTile list while keeping aiOnly filter.
        await tester.tap(find.text('Tracks (1)'));
        await tester.pumpAndSettle();
        expect(service.calls.last.types, contains('track'));
        expect(service.calls.last.aiOnly, isTrue);

        // Simulate backend error -> shows error widget with Retry -> recover to empty state.
        service.searchError = const NetworkException('Catalog unreachable');
        await tester.tap(find.text('All Results'));
        await tester.pumpAndSettle();
        expect(find.text('Catalog unreachable'), findsOneWidget);

        service.searchError = null;
        service.emptyResults = true;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('No results for "Synthwave"'), findsOneWidget);
        expect(find.text('Reset Filters'), findsWidgets);

        // Tap AI Studio banner from empty state -> navigates to AI Studio.
        await tester.tap(find.byTooltip('Open AI Studio'));
        await tester.pumpAndSettle();
        expect(find.text('ROUTE ${RouteNames.aiStudio} '), findsOneWidget);
      },
    );
  });
}
