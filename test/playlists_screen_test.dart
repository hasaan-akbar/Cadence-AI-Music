import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/playlists/models/playlist_model.dart';
import 'package:cadence_ai/features/playlists/providers/playlist_provider.dart';
import 'package:cadence_ai/features/playlists/repositories/playlist_repository.dart';
import 'package:cadence_ai/features/playlists/screens/playlists_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakePlaylistRepository extends PlaylistRepository {
  _FakePlaylistRepository({
    required this.items,
    this.isAuthenticated = true,
    this.errorToThrow,
  });

  final List<PlaylistModel> items;
  final bool isAuthenticated;
  Exception? errorToThrow;

  final List<({PlaylistsFilter filter, PlaylistsSort sort, String query})>
  calls = <({PlaylistsFilter filter, PlaylistsSort sort, String query})>[];
  final List<String> deletedIds = <String>[];

  @override
  Future<PlaylistsHubPayload> fetchPlaylistsHub({
    PlaylistsFilter filter = PlaylistsFilter.all,
    PlaylistsSort sort = PlaylistsSort.recent,
    String query = '',
    int limit = 50,
    String? accessToken,
  }) async {
    calls.add((filter: filter, sort: sort, query: query));
    if (errorToThrow != null) {
      throw errorToThrow!;
    }

    var filtered = items.where((p) {
      switch (filter) {
        case PlaylistsFilter.all:
          return true;
        case PlaylistsFilter.owned:
          return p.isOwned;
        case PlaylistsFilter.ai:
          return p.isAiGenerated;
        case PlaylistsFilter.curated:
          return p.isPublic && !p.isOwned;
      }
    }).toList();

    if (query.trim().isNotEmpty) {
      final needle = query.trim().toLowerCase();
      filtered = filtered
          .where(
            (p) =>
                p.title.toLowerCase().contains(needle) ||
                (p.description?.toLowerCase().contains(needle) ?? false),
          )
          .toList();
    }

    if (sort == PlaylistsSort.alphabetical) {
      filtered.sort(
        (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
      );
    } else if (sort == PlaylistsSort.mostTracks) {
      filtered.sort(
        (a, b) => b.resolvedTrackCount.compareTo(a.resolvedTrackCount),
      );
    }

    final featured = items.isEmpty
        ? null
        : items.firstWhere((p) => p.isAiGenerated, orElse: () => items.first);

    return PlaylistsHubPayload(
      isAuthenticated: isAuthenticated,
      activeFilter: filter,
      activeSort: sort,
      query: query,
      counts: PlaylistsHubCounts(
        all: items.length,
        owned: items.where((p) => p.isOwned).length,
        ai: items.where((p) => p.isAiGenerated).length,
        curated: items.where((p) => p.isPublic && !p.isOwned).length,
      ),
      featured: featured,
      playlists: filtered,
    );
  }

  @override
  Future<void> deletePlaylist({
    required String playlistId,
    required String accessToken,
  }) async {
    deletedIds.add(playlistId);
    items.removeWhere((p) => p.id == playlistId);
  }
}

List<PlaylistModel> _samplePlaylists() => <PlaylistModel>[
  const PlaylistModel(
    id: 'pl_ai_1',
    title: 'Midnight Pulse',
    ownerId: 'cadence_editorial',
    description: 'Nocturnal synthwave sequences curated by Cadence AI.',
    trackIds: <String>['t1', 't2', 't3', 't4', 't5'],
    trackCount: 5,
    totalDurationSeconds: 1840,
    isPublic: true,
    visibility: 'public',
    isAiGenerated: true,
    isOwned: false,
  ),
  const PlaylistModel(
    id: 'pl_user_1',
    title: 'Studio Deep Focus',
    ownerId: 'usr_a',
    description: 'Personal late-night writing mix.',
    trackIds: <String>['t1', 't2', 't3'],
    trackCount: 3,
    totalDurationSeconds: 780,
    isPublic: false,
    visibility: 'private',
    isAiGenerated: false,
    isOwned: true,
  ),
  const PlaylistModel(
    id: 'pl_curated_1',
    title: 'Analog Horizon',
    ownerId: 'cadence_editorial',
    description: 'Warm ambient tape classics.',
    trackIds: <String>['t6', 't7'],
    trackCount: 2,
    totalDurationSeconds: 610,
    isPublic: true,
    visibility: 'public',
    isAiGenerated: false,
    isOwned: false,
  ),
];

void main() {
  Widget buildApp({
    required PlaylistProvider provider,
    List<RouteSettings>? navigatedRoutes,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerProvider>(create: (_) => PlayerProvider()),
        ChangeNotifierProvider<PlaylistProvider>.value(value: provider),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: PlaylistsScreen(provider: provider),
        onGenerateRoute: (settings) {
          navigatedRoutes?.add(settings);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) =>
                Scaffold(body: Center(child: Text('Route: ${settings.name}'))),
          );
        },
      ),
    );
  }

  testWidgets(
    'renders featured highlight, user & curated playlists, filters, sort, and view toggle',
    (tester) async {
      final repo = _FakePlaylistRepository(items: _samplePlaylists());
      final provider = PlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );

      await tester.pumpWidget(buildApp(provider: provider));
      await tester.pumpAndSettle();

      expect(find.text('Playlists & Syntheses'), findsOneWidget);
      expect(find.text('AI CURATED HIGHLIGHT'), findsOneWidget);
      expect(find.text('All (3)'), findsOneWidget);
      expect(find.text('By You (1)'), findsOneWidget);
      expect(find.text('AI Curated (1)'), findsOneWidget);
      expect(find.text('Curated (2)'), findsOneWidget);
      expect(find.byKey(const Key('playlist_card_pl_user_1')), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('playlist_card_pl_curated_1')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const Key('playlist_card_pl_curated_1')),
        findsOneWidget,
      );

      // Scroll back up to filter chips.
      await tester.scrollUntilVisible(
        find.byKey(const Key('playlists_filter_owned')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('playlists_filter_owned')),
      );
      await tester.pumpAndSettle();

      // Filter by "By You".
      await tester.tap(find.byKey(const Key('playlists_filter_owned')));
      await tester.pumpAndSettle();
      expect(repo.calls.last.filter, PlaylistsFilter.owned);
      expect(find.byKey(const Key('playlist_card_pl_user_1')), findsOneWidget);
      expect(find.byKey(const Key('playlist_card_pl_curated_1')), findsNothing);

      // Switch back to All and toggle List View.
      await tester.tap(find.byKey(const Key('playlists_filter_all')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('playlists_list_toggle')),
      );
      await tester.tap(find.byKey(const Key('playlists_list_toggle')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('playlist_list_tile_pl_user_1')),
        findsOneWidget,
      );

      // Open sort sheet and select Title (A-Z).
      await tester.tap(find.byKey(const Key('playlists_sort_button')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('playlists_sort_option_alphabetical')),
      );
      await tester.pumpAndSettle();
      expect(repo.calls.last.sort, PlaylistsSort.alphabetical);
    },
  );

  testWidgets(
    'navigates to Create Playlist, AI Playlist Generator, and Playlist Details',
    (tester) async {
      final navigated = <RouteSettings>[];
      final repo = _FakePlaylistRepository(items: _samplePlaylists());
      final provider = PlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );

      await tester.pumpWidget(
        buildApp(provider: provider, navigatedRoutes: navigated),
      );
      await tester.pumpAndSettle();

      // Tap New Playlist -> RouteNames.createPlaylist.
      await tester.tap(find.byKey(const Key('playlists_new_playlist_button')));
      await tester.pumpAndSettle();
      expect(navigated.last.name, RouteNames.createPlaylist);
      Navigator.of(
        tester.element(find.text('Route: ${RouteNames.createPlaylist}')),
      ).pop();
      await tester.pumpAndSettle();

      // Tap AI Synthesize -> RouteNames.aiPlaylistGenerator.
      await tester.tap(find.byKey(const Key('playlists_ai_synthesize_button')));
      await tester.pumpAndSettle();
      expect(navigated.last.name, RouteNames.aiPlaylistGenerator);
      Navigator.of(
        tester.element(find.text('Route: ${RouteNames.aiPlaylistGenerator}')),
      ).pop();
      await tester.pumpAndSettle();

      // Tap a playlist card -> RouteNames.playlistDetails with playlist ID.
      await tester.scrollUntilVisible(
        find.byKey(const Key('playlist_card_pl_user_1')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('playlist_card_pl_user_1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('playlist_card_pl_user_1')));
      await tester.pumpAndSettle();
      expect(navigated.last.name, RouteNames.playlistDetails);
      expect(navigated.last.arguments, 'pl_user_1');
      Navigator.of(
        tester.element(find.text('Route: ${RouteNames.playlistDetails}')),
      ).pop();
      await tester.pumpAndSettle();

      // Submit AI prompt card -> forwards prompt argument.
      await tester.scrollUntilVisible(
        find.byKey(const Key('playlists_ai_prompt_input')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('playlists_ai_prompt_submit')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('playlists_ai_prompt_input')),
        'Rainy neon ambient',
      );
      await tester.tap(find.byKey(const Key('playlists_ai_prompt_submit')));
      await tester.pumpAndSettle();
      expect(navigated.last.name, RouteNames.aiPlaylistGenerator);
      expect(navigated.last.arguments, 'Rainy neon ambient');
    },
  );

  testWidgets(
    'owned playlist supports delete with confirmation; guest gets Sign In prompt on New Playlist',
    (tester) async {
      final repo = _FakePlaylistRepository(items: _samplePlaylists());
      final provider = PlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );

      await tester.pumpWidget(buildApp(provider: provider));
      await tester.pumpAndSettle();

      // Non-owned curated playlist does NOT expose Delete Playlist.
      await tester.scrollUntilVisible(
        find.byKey(const Key('playlist_more_pl_curated_1')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('playlist_more_pl_curated_1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('playlist_more_pl_curated_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('playlist_option_open')), findsOneWidget);
      expect(find.byKey(const Key('playlist_option_delete')), findsNothing);
      Navigator.of(
        tester.element(find.byKey(const Key('playlist_option_open'))),
      ).pop();
      await tester.pumpAndSettle();

      // Owned playlist exposes Delete Playlist and removes item after confirm.
      await tester.scrollUntilVisible(
        find.byKey(const Key('playlist_more_pl_user_1')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('playlist_more_pl_user_1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('playlist_more_pl_user_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('playlist_option_delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('playlist_confirm_delete_button')));
      await tester.pumpAndSettle();
      expect(repo.deletedIds, <String>['pl_user_1']);
      expect(find.byKey(const Key('playlist_card_pl_user_1')), findsNothing);
    },
  );

  testWidgets('guest tapping New Playlist sees Sign In prompt', (tester) async {
    final guestRepo = _FakePlaylistRepository(
      items: _samplePlaylists().where((p) => p.isPublic).toList(),
      isAuthenticated: false,
    );
    final guestProvider = PlaylistProvider(repository: guestRepo);
    await tester.pumpWidget(buildApp(provider: guestProvider));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('playlists_new_playlist_button')));
    await tester.pumpAndSettle();
    expect(
      find.text('Sign in to create and save personal playlists.'),
      findsOneWidget,
    );
  });

  testWidgets('handles empty state, session expired (401), and error retry', (
    tester,
  ) async {
    // 1. Error state with retry recovery.
    final repo = _FakePlaylistRepository(
      items: <PlaylistModel>[],
      errorToThrow: const NetworkException('Backend offline'),
    );
    final provider = PlaylistProvider(repository: repo);

    await tester.pumpWidget(buildApp(provider: provider));
    await tester.pumpAndSettle();
    expect(find.text('Backend offline'), findsOneWidget);

    repo.errorToThrow = null;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('No Playlists Yet'), findsOneWidget);

    // 2. Expired session (401) state.
    final expiredRepo = _FakePlaylistRepository(
      items: <PlaylistModel>[],
      errorToThrow: const UnauthorizedNetworkException('Session expired.'),
    );
    final expiredProvider = PlaylistProvider(repository: expiredRepo);
    await tester.pumpWidget(buildApp(provider: expiredProvider));
    await tester.pumpAndSettle();
    expect(find.text('Session Expired'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });
}
