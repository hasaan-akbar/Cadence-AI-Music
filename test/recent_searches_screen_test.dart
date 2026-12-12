import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/search/providers/search_provider.dart';
import 'package:cadence_ai/features/search/repositories/search_repository.dart';
import 'package:cadence_ai/features/search/screens/recent_searches_screen.dart';
import 'package:cadence_ai/features/search/services/search_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _StubRecentSearchService extends SearchService {
  Object? fetchError;
  Object? deleteError;
  final List<String> deletedIds = <String>[];
  int clearAllCalls = 0;
  int fetchCalls = 0;
  final List<String> submittedQueries = <String>[];

  List<Map<String, dynamic>> serverItems = <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 'srch_1',
      'query': 'Kaelen Vance',
      'category': 'artist',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    },
    <String, dynamic>{
      'id': 'srch_2',
      'query': '432Hz Study Waves',
      'category': 'track',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    },
    <String, dynamic>{
      'id': 'srch_3',
      'query': 'Late Night Synthwave',
      'category': 'all',
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    },
  ];

  @override
  Future<Map<String, dynamic>> fetchRecentSearches({
    required String accessToken,
    int limit = 25,
  }) async {
    fetchCalls++;
    if (fetchError != null) throw fetchError!;
    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{'recentSearches': serverItems},
    };
  }

  @override
  Future<void> deleteRecentSearch({
    required String searchId,
    required String accessToken,
  }) async {
    if (deleteError != null) throw deleteError!;
    deletedIds.add(searchId);
    serverItems = serverItems.where((e) => e['id'] != searchId).toList();
  }

  @override
  Future<void> clearRecentSearches({required String accessToken}) async {
    clearAllCalls++;
    serverItems = <Map<String, dynamic>>[];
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
    submittedQueries.add(query);
    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'query': query,
        'type': type,
        'results': <Object>[],
        'suggestions': <String>[],
        'savedRecentSearch': <String, dynamic>{
          'id': 'srch_saved',
          'query': query.trim(),
          'category': type,
          'createdAt': DateTime.now().toUtc().toIso8601String(),
        },
      },
    };
  }
}

Widget _harness(SearchProvider provider) {
  return MaterialApp(
    theme: AppTheme.darkTheme,
    home: RecentSearchesScreen(provider: provider),
    onGenerateRoute: (settings) => MaterialPageRoute<void>(
      settings: settings,
      builder: (_) =>
          Scaffold(appBar: AppBar(), body: Text('ROUTE ${settings.name}')),
    ),
  );
}

void _setPhoneViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(393, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

void main() {
  group('RecentSearchesScreen retrieval, deletion, clear-all & navigation', () {
    testWidgets(
      'retrieves persisted history, filters by category, deletes individually, clears all, and opens SearchResults on tap',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubRecentSearchService();
        final provider = SearchProvider(
          repository: SearchRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(_harness(provider));
        await tester.pumpAndSettle();

        expect(service.fetchCalls, 1);
        expect(find.text('Recent Searches'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('Kaelen Vance'), findsOneWidget);
        expect(find.text('432Hz Study Waves'), findsOneWidget);
        expect(find.text('Late Night Synthwave'), findsOneWidget);

        // Local category filter shows only Artists.
        await tester.tap(find.text('Artists'));
        await tester.pumpAndSettle();
        expect(find.text('Kaelen Vance'), findsOneWidget);
        expect(find.text('432Hz Study Waves'), findsNothing);

        // Tap Kaelen Vance -> runs search and routes to SearchResultsScreen.
        await tester.tap(find.text('Kaelen Vance'));
        await tester.pumpAndSettle();
        expect(service.submittedQueries, contains('Kaelen Vance'));
        expect(find.text('ROUTE ${RouteNames.searchResults}'), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();

        // Switch back to All and delete an individual entry.
        await tester.tap(find.text('All'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Remove search').first);
        await tester.pumpAndSettle();
        expect(service.deletedIds, hasLength(1));

        // Clear All removes remaining entries and shows empty state.
        await tester.tap(find.text('Clear All'));
        await tester.pumpAndSettle();
        expect(service.clearAllCalls, 1);
        expect(find.text('No recent searches'), findsOneWidget);
      },
    );

    testWidgets(
      'shows error + Retry on initial fetch failure and rolls back failed individual delete',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubRecentSearchService()
          ..fetchError = const NetworkException('History service offline');
        final provider = SearchProvider(
          repository: SearchRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        addTearDown(provider.dispose);

        await tester.pumpWidget(_harness(provider));
        await tester.pumpAndSettle();

        expect(find.text('History service offline'), findsOneWidget);

        // Recover on Retry.
        service.fetchError = null;
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();
        expect(find.text('Kaelen Vance'), findsOneWidget);

        // Individual delete failure rolls back item and displays error notice.
        service.deleteError = const NetworkException('Delete rejected');
        await tester.tap(find.byTooltip('Remove search').first);
        await tester.pumpAndSettle();
        expect(find.text('Kaelen Vance'), findsOneWidget);
        expect(find.text('Delete rejected'), findsOneWidget);
      },
    );
  });
}
