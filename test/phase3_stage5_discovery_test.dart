import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/features/online_music/models/online_track_model.dart';
import 'package:cadence_ai/features/online_music/providers/online_music_provider.dart';
import 'package:cadence_ai/features/online_music/screens/online_album_detail_screen.dart';
import 'package:cadence_ai/features/online_music/screens/online_artist_detail_screen.dart';
import 'package:cadence_ai/features/online_music/services/online_music_service.dart';
import 'package:cadence_ai/features/online_music/widgets/online_music_discovery_section.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _MockPlaybackService extends PlaybackService {
  _MockPlaybackService()
    : super(
        audioPlayerService: AudioPlayerService(),
        audioSessionService: AudioSessionService(),
      );

  final List<TrackModel> loadedTracks = <TrackModel>[];

  @override
  Future<Duration?> loadAndPlay(
    TrackModel track, {
    Map<String, String>? headers,
    required double volume,
    required PlayerRepeatMode repeatMode,
  }) async {
    loadedTracks.add(track);
    return track.duration;
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {}
}

class _FakeStage5OnlineMusicService extends OnlineMusicService {
  _FakeStage5OnlineMusicService({
    this.failDiscovery = false,
    this.failArtistTracks = false,
    this.emptyArtistTracks = false,
  });

  final bool failDiscovery;
  final bool failArtistTracks;
  final bool emptyArtistTracks;

  static const _track1 = OnlineTrackModel(
    id: '101',
    sourceTrackId: '101',
    name: 'Midnight Pulse',
    artistId: '9001',
    artistName: 'Luna Park',
    albumId: '5001',
    albumName: 'Nocturne',
    audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=101&format=mp32',
    durationSeconds: 215,
    genre: 'Electronic',
    licenseName: 'CC BY-NC-SA 3.0',
    licenseUrl: 'https://creativecommons.org/licenses/by-nc-sa/3.0/',
    shareUrl: 'https://www.jamendo.com/track/101',
    attributionText: '"Midnight Pulse" by Luna Park — CC BY-NC-SA 3.0 — via Jamendo',
    source: 'jamendo',
  );

  static const _track2 = OnlineTrackModel(
    id: '102',
    sourceTrackId: '102',
    name: 'Solar Drift',
    artistId: '9001',
    artistName: 'Luna Park',
    albumId: '5001',
    albumName: 'Nocturne',
    audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=102&format=mp32',
    durationSeconds: 198,
    genre: 'Ambient',
    licenseName: 'CC BY 3.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/3.0/',
    shareUrl: 'https://www.jamendo.com/track/102',
    attributionText: '"Solar Drift" by Luna Park — CC BY 3.0 — via Jamendo',
    source: 'jamendo',
  );

  static const _artist1 = OnlineArtistModel(
    id: '9001',
    name: 'Luna Park',
    joinDate: '2021-03-14',
    source: 'jamendo',
  );

  static const _artist2 = OnlineArtistModel(
    id: '9002',
    name: 'Kairo Synth',
    source: 'jamendo',
  );

  static const _album1 = OnlineAlbumModel(
    id: '5001',
    name: 'Nocturne',
    artistId: '9001',
    artistName: 'Luna Park',
    releaseDate: '2024-05-10',
    source: 'jamendo',
  );

  static const _album2 = OnlineAlbumModel(
    id: '5002',
    name: 'Daybreak',
    artistId: '9002',
    artistName: 'Kairo Synth',
    releaseDate: '2024-08-01',
    source: 'jamendo',
  );

  @override
  Future<OnlineTrackPageResult> getTrendingTracks({
    int limit = 20,
    int offset = 0,
    String order = 'popularity_week',
  }) async {
    if (failDiscovery) throw Exception('Backend unavailable');
    if (offset > 0) {
      return const OnlineTrackPageResult(
        tracks: <OnlineTrackModel>[_track2],
        limit: 12,
        offset: 1,
        hasMore: false,
      );
    }
    return const OnlineTrackPageResult(
      tracks: <OnlineTrackModel>[_track1],
      limit: 12,
      offset: 0,
      hasMore: true,
    );
  }

  @override
  Future<List<OnlineGenreModel>> getGenres() async {
    if (failDiscovery) throw Exception('Backend unavailable');
    return const <OnlineGenreModel>[
      OnlineGenreModel(id: 'ambient', name: 'Ambient', trackCount: 12),
      OnlineGenreModel(id: 'electronic', name: 'Electronic', trackCount: 9),
    ];
  }

  @override
  Future<OnlineTrackPageResult> getTracksByGenre({
    required String genre,
    int limit = 20,
    int offset = 0,
  }) async {
    return const OnlineTrackPageResult(
      tracks: <OnlineTrackModel>[_track2],
      limit: 15,
      offset: 0,
      hasMore: false,
    );
  }

  @override
  Future<OnlineArtistPageResult> getPopularArtists({
    int limit = 12,
    int offset = 0,
    String order = 'popularity_week',
  }) async {
    if (offset > 0) {
      return const OnlineArtistPageResult(
        artists: <OnlineArtistModel>[_artist2],
        limit: 12,
        offset: 1,
        hasMore: false,
      );
    }
    return const OnlineArtistPageResult(
      artists: <OnlineArtistModel>[_artist1],
      limit: 12,
      offset: 0,
      hasMore: true,
    );
  }

  @override
  Future<OnlineArtistModel?> getArtistDetails(String artistId) async => _artist1;

  @override
  Future<OnlineTrackPageResult> getArtistTracks({
    required String artistId,
    int limit = 20,
    int offset = 0,
  }) async {
    if (failArtistTracks) throw Exception('Artist tracks failed');
    if (emptyArtistTracks) {
      return const OnlineTrackPageResult(tracks: <OnlineTrackModel>[]);
    }
    return const OnlineTrackPageResult(
      tracks: <OnlineTrackModel>[_track1, _track2],
      limit: 20,
      offset: 0,
      hasMore: false,
    );
  }

  @override
  Future<OnlineAlbumPageResult> getFeaturedAlbums({
    int limit = 12,
    int offset = 0,
    String order = 'popularity_week',
  }) async {
    if (offset > 0) {
      return const OnlineAlbumPageResult(
        albums: <OnlineAlbumModel>[_album2],
        limit: 12,
        offset: 1,
        hasMore: false,
      );
    }
    return const OnlineAlbumPageResult(
      albums: <OnlineAlbumModel>[_album1],
      limit: 12,
      offset: 0,
      hasMore: true,
    );
  }

  @override
  Future<OnlineAlbumModel?> getAlbumDetails(String albumId) async => _album1;

  @override
  Future<OnlineTrackPageResult> getAlbumTracks({
    required String albumId,
    int limit = 20,
    int offset = 0,
  }) async {
    return const OnlineTrackPageResult(
      tracks: <OnlineTrackModel>[_track1, _track2],
      limit: 20,
      offset: 0,
      hasMore: false,
    );
  }
}

Widget _wrapWithProviders({
  required OnlineMusicProvider onlineProvider,
  required QueueProvider queueProvider,
  required PlayerProvider playerProvider,
  required Widget child,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<OnlineMusicProvider>.value(value: onlineProvider),
      ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
      ChangeNotifierProvider<PlayerProvider>.value(value: playerProvider),
    ],
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

void main() {
  group('Phase 3 / Stage 5 — Flutter Discovery, Artist, Album, Genre & Queue Integration', () {
    testWidgets('1, 2, 4, 6, 7, 10. renders trending, genres, popular artists & featured albums with pagination', (tester) async {
      final online = OnlineMusicProvider(service: _FakeStage5OnlineMusicService());
      final queue = QueueProvider();
      final playback = _MockPlaybackService();
      final player = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
      );
      addTearDown(() {
        online.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _wrapWithProviders(
          onlineProvider: online,
          queueProvider: queue,
          playerProvider: player,
          child: const SingleChildScrollView(
            child: OnlineMusicDiscoverySection(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Midnight Pulse'), findsOneWidget);
      expect(find.text('Popular Artists'), findsOneWidget);
      expect(find.text('Luna Park'), findsWidgets);
      expect(find.text('Featured Albums'), findsOneWidget);
      expect(find.text('Nocturne'), findsOneWidget);

      // Pagination for trending, artists, and albums
      await online.loadMoreTrending();
      await online.loadMoreArtists();
      await online.loadMoreAlbums();
      await tester.pumpAndSettle();
      expect(online.trendingTracks.length, 2);
      expect(online.popularArtists.length, 2);
      expect(online.featuredAlbums.length, 2);

      // Genre browsing -> selects Ambient genre and shows genre track
      await tester.tap(find.text('Ambient'));
      await tester.pumpAndSettle();
      expect(online.selectedGenre, 'ambient');
      expect(find.text('Solar Drift'), findsOneWidget);
    });

    testWidgets('3, 11, 12, 13. artist detail screen plays tracks, queues tracks & preserves Stage 3 licensing', (tester) async {
      final online = OnlineMusicProvider(service: _FakeStage5OnlineMusicService());
      final queue = QueueProvider();
      final playback = _MockPlaybackService();
      final player = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
      );
      addTearDown(() {
        online.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _wrapWithProviders(
          onlineProvider: online,
          queueProvider: queue,
          playerProvider: player,
          child: const OnlineArtistDetailScreen(artistId: '9001'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Luna Park'), findsWidgets);
      expect(find.text('Jamendo Artist • Since 2021-03-14'), findsOneWidget);
      expect(find.text('Midnight Pulse'), findsOneWidget);

      // Tap Play All -> loads track with Stage 3 licensing preserved
      await tester.tap(find.text('Play All'));
      await tester.pumpAndSettle();
      expect(playback.loadedTracks.length, 1);
      expect(playback.loadedTracks.first.id, 'jamendo_101');
      expect(playback.loadedTracks.first.licenseName, 'CC BY-NC-SA 3.0');
      expect(playback.loadedTracks.first.attributionText, contains('Luna Park'));

      // Tap Queue All -> appends tracks to queue
      final beforeCount = queue.length;
      await tester.tap(find.text('Queue All'));
      await tester.pumpAndSettle();
      expect(queue.length, beforeCount + 2);
    });

    testWidgets('5, 11, 12. album detail screen plays album sequentially and queues without overwriting existing queue', (tester) async {
      final online = OnlineMusicProvider(service: _FakeStage5OnlineMusicService());
      final queue = QueueProvider();
      final playback = _MockPlaybackService();
      final player = PlayerProvider(
        repository: PlayerRepository(playbackService: playback),
        queueProvider: queue,
      );
      addTearDown(() {
        online.dispose();
        player.dispose();
        queue.dispose();
      });

      // Seed existing track in queue before opening album.
      queue.addToQueue(
        _FakeStage5OnlineMusicService._track2.toTrackModel(),
      );

      await tester.pumpWidget(
        _wrapWithProviders(
          onlineProvider: online,
          queueProvider: queue,
          playerProvider: player,
          child: const OnlineAlbumDetailScreen(albumId: '5001'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nocturne'), findsWidgets);
      expect(find.text('Released 2024-05-10 • Jamendo'), findsOneWidget);

      // Queue Album preserves existing track and appends 2 album tracks.
      await tester.tap(find.text('Queue Album'));
      await tester.pumpAndSettle();
      expect(queue.length, 3);

      // Play Album starts sequential playback from track 1.
      await tester.tap(find.text('Play Album'));
      await tester.pumpAndSettle();
      expect(playback.loadedTracks.first.id, 'jamendo_101');
      expect(queue.queue.map((t) => t.id).toList(), <String>['jamendo_101', 'jamendo_102']);
    });

    testWidgets('8 & 9. empty and error states render gracefully with Retry', (tester) async {
      final emptyOnline = OnlineMusicProvider(
        service: _FakeStage5OnlineMusicService(emptyArtistTracks: true),
      );
      final queue = QueueProvider();
      final player = PlayerProvider(
        repository: PlayerRepository(playbackService: _MockPlaybackService()),
        queueProvider: queue,
      );
      addTearDown(() {
        emptyOnline.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _wrapWithProviders(
          onlineProvider: emptyOnline,
          queueProvider: queue,
          playerProvider: player,
          child: const OnlineArtistDetailScreen(artistId: '9001'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('No streamable tracks available for this artist.'),
        findsOneWidget,
      );

      final failingOnline = OnlineMusicProvider(
        service: _FakeStage5OnlineMusicService(failArtistTracks: true),
      );
      addTearDown(failingOnline.dispose);

      await tester.pumpWidget(
        _wrapWithProviders(
          onlineProvider: failingOnline,
          queueProvider: queue,
          playerProvider: player,
          child: const OnlineArtistDetailScreen(
            key: ValueKey<String>('failing_artist'),
            artistId: '9001',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);

      final failingDiscovery = OnlineMusicProvider(
        service: _FakeStage5OnlineMusicService(failDiscovery: true),
      );
      addTearDown(failingDiscovery.dispose);
      await failingDiscovery.loadDiscovery();
      expect(failingDiscovery.discoveryFailure, isNotNull);
    });
  });
}
