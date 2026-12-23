import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/playlists/models/playlist_model.dart';
import 'package:cadence_ai/features/playlists/providers/playlist_provider.dart';
import 'package:cadence_ai/features/playlists/repositories/playlist_repository.dart';
import 'package:cadence_ai/features/playlists/screens/playlist_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakePlaylistDetailsRepository extends PlaylistRepository {
  _FakePlaylistDetailsRepository({
    required this.playlist,
    required this.tracks,
    required this.catalogTracks,
    this.canEdit = true,
    this.errorToThrow,
  });

  PlaylistModel playlist;
  List<PlaylistTrackItem> tracks;
  final List<PlaylistTrackItem> catalogTracks;
  bool canEdit;
  Exception? errorToThrow;

  final List<String> addedTrackIds = <String>[];
  final List<String> removedTrackIds = <String>[];
  final List<Map<String, Object?>> updateCalls = <Map<String, Object?>>[];
  final List<String> playedTrackIds = <String>[];

  PlaylistDetailsPayload _currentPayload() {
    final duration = tracks.fold<int>(0, (s, t) => s + t.durationSeconds);
    final updatedPlaylist = PlaylistModel(
      id: playlist.id,
      title: playlist.title,
      ownerId: playlist.ownerId,
      description: playlist.description,
      coverUrl: playlist.coverUrl,
      trackIds: tracks.map((t) => t.id).toList(growable: false),
      trackCount: tracks.length,
      totalDurationSeconds: duration,
      isPublic: playlist.isPublic,
      visibility: playlist.resolvedVisibility,
      isAiGenerated: playlist.isAiGenerated,
      isOwned: canEdit,
    );
    return PlaylistDetailsPayload(
      playlist: updatedPlaylist,
      tracks: List<PlaylistTrackItem>.from(tracks),
      canEdit: canEdit,
      totalDurationSeconds: duration,
    );
  }

  @override
  Future<PlaylistDetailsPayload> fetchPlaylistDetails(
    String playlistId, {
    String? accessToken,
  }) async {
    if (errorToThrow != null) throw errorToThrow!;
    return _currentPayload();
  }

  @override
  Future<PlaylistDetailsPayload> updatePlaylist({
    required String playlistId,
    String? name,
    bool includeDescription = false,
    String? description,
    String? visibility,
    bool includeArtworkUrl = false,
    String? artworkUrl,
    String? artworkMediaId,
    List<String>? trackIds,
    required String accessToken,
  }) async {
    updateCalls.add(<String, Object?>{
      'name': name,
      'description': description,
      'visibility': visibility,
      'trackIds': trackIds,
    });
    if (errorToThrow != null) throw errorToThrow!;
    if (trackIds != null) {
      final byId = <String, PlaylistTrackItem>{for (final t in tracks) t.id: t};
      tracks = <PlaylistTrackItem>[
        for (final id in trackIds)
          if (byId.containsKey(id)) byId[id]!,
      ];
    }
    playlist = PlaylistModel(
      id: playlist.id,
      title: name ?? playlist.title,
      ownerId: playlist.ownerId,
      description: includeDescription ? description : playlist.description,
      coverUrl: includeArtworkUrl ? artworkUrl : playlist.coverUrl,
      trackIds: tracks.map((t) => t.id).toList(growable: false),
      trackCount: tracks.length,
      isPublic: (visibility ?? playlist.resolvedVisibility) == 'public',
      visibility: visibility ?? playlist.resolvedVisibility,
      isOwned: canEdit,
    );
    return _currentPayload();
  }

  @override
  Future<PlaylistDetailsPayload> addTrackToPlaylist({
    required String playlistId,
    required String trackId,
    required String accessToken,
  }) async {
    addedTrackIds.add(trackId);
    final found = catalogTracks.firstWhere((t) => t.id == trackId);
    if (!tracks.any((t) => t.id == trackId)) {
      tracks = <PlaylistTrackItem>[...tracks, found];
    }
    return _currentPayload();
  }

  @override
  Future<PlaylistDetailsPayload> removeTrackFromPlaylist({
    required String playlistId,
    required String trackId,
    required String accessToken,
  }) async {
    removedTrackIds.add(trackId);
    tracks = tracks.where((t) => t.id != trackId).toList();
    return _currentPayload();
  }

  @override
  Future<List<PlaylistTrackItem>> searchCatalogTracks({
    required String query,
    int limit = 20,
    String? accessToken,
  }) async {
    final needle = query.toLowerCase();
    return catalogTracks
        .where(
          (t) =>
              t.title.toLowerCase().contains(needle) ||
              t.artistName.toLowerCase().contains(needle),
        )
        .toList(growable: false);
  }

  @override
  Future<void> recordTrackPlay({
    required String trackId,
    required String accessToken,
  }) async {
    playedTrackIds.add(trackId);
  }
}

List<PlaylistTrackItem> _initialTracks() => const <PlaylistTrackItem>[
  PlaylistTrackItem(
    id: 'trk_1',
    title: 'Neon Rain Arpeggio',
    artistId: 'art_1',
    artistName: 'Kaelen Vance',
    albumId: 'alb_1',
    audioUrl: '/api/v1/media/trk_1/stream',
    durationSeconds: 210,
  ),
  PlaylistTrackItem(
    id: 'trk_2',
    title: 'Midnight Resonance',
    artistId: 'art_1',
    artistName: 'Kaelen Vance',
    albumId: 'alb_1',
    audioUrl: '/api/v1/media/trk_2/stream',
    durationSeconds: 245,
    isLiked: true,
  ),
];

List<PlaylistTrackItem> _catalogTracks() => const <PlaylistTrackItem>[
  PlaylistTrackItem(
    id: 'trk_1',
    title: 'Neon Rain Arpeggio',
    artistId: 'art_1',
    artistName: 'Kaelen Vance',
    audioUrl: '/api/v1/media/trk_1/stream',
    durationSeconds: 210,
  ),
  PlaylistTrackItem(
    id: 'trk_3',
    title: 'Obsidian Echo',
    artistId: 'art_2',
    artistName: 'Sable Synth',
    audioUrl: '/api/v1/media/trk_3/stream',
    durationSeconds: 198,
  ),
];

void main() {
  Widget buildApp({
    required PlaylistProvider playlistProvider,
    required PlayerProvider playerProvider,
    required QueueProvider queueProvider,
    String playlistId = 'pl_1',
    List<RouteSettings>? navigatedRoutes,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<PlaylistProvider>.value(value: playlistProvider),
        ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
        ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
      ],
      child: MaterialApp(
        theme: ThemeData.dark(),
        home: PlaylistDetailsScreen(
          playlistId: playlistId,
          provider: playlistProvider,
        ),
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
    'renders playlist tracks and supports Play and Shuffle via PlayerProvider & QueueProvider',
    (tester) async {
      final repo = _FakePlaylistDetailsRepository(
        playlist: const PlaylistModel(
          id: 'pl_1',
          title: 'Studio Deep Focus',
          ownerId: 'usr_a',
          description: 'Nocturnal beats for late coding.',
          isPublic: false,
          visibility: 'private',
          isOwned: true,
        ),
        tracks: _initialTracks(),
        catalogTracks: _catalogTracks(),
      );
      final playlistProvider = PlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      final playerProvider = PlayerProvider();
      addTearDown(playerProvider.dispose);
      final queueProvider = QueueProvider();

      await tester.pumpWidget(
        buildApp(
          playlistProvider: playlistProvider,
          playerProvider: playerProvider,
          queueProvider: queueProvider,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Studio Deep Focus'), findsWidgets);
      expect(find.text('Nocturnal beats for late coding.'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('playlist_track_tile_trk_2')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const Key('playlist_track_tile_trk_1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('playlist_track_tile_trk_2')),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.byKey(const Key('playlist_details_play_button')),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('playlist_details_play_button')),
      );
      await tester.pumpAndSettle();

      // Play loads ordered queue and starts track 0.
      await tester.tap(find.byKey(const Key('playlist_details_play_button')));
      await tester.pumpAndSettle();
      expect(queueProvider.queue.map((t) => t.id).toList(), <String>[
        'trk_1',
        'trk_2',
      ]);
      expect(playerProvider.state.currentTrack?.id, 'trk_1');

      // Shuffle populates queue with all tracks and starts playback.
      await tester.tap(
        find.byKey(const Key('playlist_details_shuffle_button')),
      );
      await tester.pumpAndSettle();
      expect(queueProvider.queue.length, 2);
      expect(playerProvider.state.currentTrack, isNotNull);
    },
  );

  testWidgets(
    'owner can edit playlist, add a track from search, reorder, and remove a track',
    (tester) async {
      final repo = _FakePlaylistDetailsRepository(
        playlist: const PlaylistModel(
          id: 'pl_1',
          title: 'Studio Deep Focus',
          ownerId: 'usr_a',
          isPublic: false,
          visibility: 'private',
          isOwned: true,
        ),
        tracks: _initialTracks(),
        catalogTracks: _catalogTracks(),
        canEdit: true,
      );
      final playlistProvider = PlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      final playerProvider = PlayerProvider();
      addTearDown(playerProvider.dispose);
      final queueProvider = QueueProvider();

      await tester.pumpWidget(
        buildApp(
          playlistProvider: playlistProvider,
          playerProvider: playerProvider,
          queueProvider: queueProvider,
        ),
      );
      await tester.pumpAndSettle();

      // 1. Edit playlist title & visibility.
      await tester.tap(find.byKey(const Key('playlist_details_edit_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('edit_playlist_name_input')),
        'Renamed Synth Vault',
      );
      await tester.tap(
        find.byKey(const Key('edit_playlist_visibility_public')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('edit_playlist_save_button')));
      await tester.pumpAndSettle();
      expect(find.text('Renamed Synth Vault'), findsWidgets);
      expect(repo.updateCalls.last['visibility'], 'public');

      // 2. Add a track via Add Tracks bottom sheet.
      await tester.tap(
        find.byKey(const Key('playlist_details_add_tracks_button')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('add_tracks_search_input')),
        'Obsidian',
      );
      await tester.tap(find.byKey(const Key('add_tracks_search_submit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('add_track_confirm_trk_3')));
      await tester.pumpAndSettle();
      expect(repo.addedTrackIds, <String>['trk_3']);
      Navigator.of(
        tester.element(find.byKey(const Key('add_tracks_search_input'))),
      ).pop();
      await tester.pumpAndSettle();

      // 3. Remove track trk_1 via track options sheet.
      await tester.scrollUntilVisible(
        find.byKey(const Key('playlist_track_more_trk_1')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('playlist_track_more_trk_1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('playlist_track_more_trk_1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('track_option_remove')));
      await tester.pumpAndSettle();
      expect(repo.removedTrackIds, <String>['trk_1']);
      expect(find.byKey(const Key('playlist_track_tile_trk_1')), findsNothing);
    },
  );

  testWidgets(
    'non-owner sees read-only playlist without edit, add, or remove controls',
    (tester) async {
      final repo = _FakePlaylistDetailsRepository(
        playlist: const PlaylistModel(
          id: 'pl_curated',
          title: 'Analog Horizon',
          ownerId: 'cadence_editorial',
          isPublic: true,
          visibility: 'public',
          isOwned: false,
        ),
        tracks: _initialTracks(),
        catalogTracks: _catalogTracks(),
        canEdit: false,
      );
      final playlistProvider = PlaylistProvider(repository: repo);
      final playerProvider = PlayerProvider();
      addTearDown(playerProvider.dispose);
      final queueProvider = QueueProvider();

      await tester.pumpWidget(
        buildApp(
          playlistProvider: playlistProvider,
          playerProvider: playerProvider,
          queueProvider: queueProvider,
          playlistId: 'pl_curated',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Read-Only'), findsOneWidget);
      expect(
        find.byKey(const Key('playlist_details_edit_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('playlist_details_add_tracks_button')),
        findsNothing,
      );

      // Track options sheet hides Remove / Move actions for non-owner.
      await tester.scrollUntilVisible(
        find.byKey(const Key('playlist_track_more_trk_1')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('playlist_track_more_trk_1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('playlist_track_more_trk_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('track_option_play')), findsOneWidget);
      expect(find.byKey(const Key('track_option_remove')), findsNothing);
      expect(find.byKey(const Key('track_option_move_down')), findsNothing);
    },
  );

  testWidgets('handles 403 Private Playlist and 401 Sign In Required states', (
    tester,
  ) async {
    final navigated = <RouteSettings>[];
    final forbiddenRepo = _FakePlaylistDetailsRepository(
      playlist: const PlaylistModel(id: 'pl_priv', title: '', ownerId: 'other'),
      tracks: const <PlaylistTrackItem>[],
      catalogTracks: const <PlaylistTrackItem>[],
      errorToThrow: const NetworkException(
        'Private playlist.',
        statusCode: 403,
      ),
    );
    await tester.pumpWidget(
      buildApp(
        playlistProvider: PlaylistProvider(repository: forbiddenRepo),
        playerProvider: PlayerProvider(),
        queueProvider: QueueProvider(),
        playlistId: 'pl_priv',
        navigatedRoutes: navigated,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Private Playlist'), findsOneWidget);

    final unauthRepo = _FakePlaylistDetailsRepository(
      playlist: const PlaylistModel(
        id: 'pl_priv2',
        title: '',
        ownerId: 'other',
      ),
      tracks: const <PlaylistTrackItem>[],
      catalogTracks: const <PlaylistTrackItem>[],
      errorToThrow: const UnauthorizedNetworkException(
        'Sign in to view this private playlist.',
      ),
    );
    await tester.pumpWidget(
      buildApp(
        playlistProvider: PlaylistProvider(repository: unauthRepo),
        playerProvider: PlayerProvider(),
        queueProvider: QueueProvider(),
        playlistId: 'pl_priv2',
        navigatedRoutes: navigated,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign In Required'), findsOneWidget);
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();
    expect(navigated.last.name, RouteNames.signIn);
  });
}
