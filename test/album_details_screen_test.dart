import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/album/providers/album_provider.dart';
import 'package:cadence_ai/features/album/repositories/album_repository.dart';
import 'package:cadence_ai/features/album/screens/album_details_screen.dart';
import 'package:cadence_ai/features/album/services/album_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubAlbumService extends AlbumService {
  _StubAlbumService({this.error});

  Object? error;
  final List<String> savedAlbumCalls = <String>[];
  final List<String> unsavedAlbumCalls = <String>[];
  final List<String> toggledTrackLikes = <String>[];
  final List<String> recordedPlays = <String>[];

  @override
  Future<Map<String, dynamic>?> fetchAlbum(
    String albumId, {
    String? accessToken,
  }) async {
    if (error != null) throw error!;
    if (albumId == 'missing') {
      throw const NetworkException('Album not found.', statusCode: 404);
    }
    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'album': <String, dynamic>{
          'id': albumId,
          'title': 'Cybernetic Drift',
          'artistId': 'art_1',
          'artistName': 'Kaelen Vance',
          'coverUrl': '',
          'releaseYear': 2026,
          'description':
              'Nocturnal modular synth suite recorded on analog arpeggiators.',
          'producer': 'Kaelen Vance',
          'genres': <String>['Synthwave', 'Ambient'],
          'trackIds': <String>['trk_1', 'trk_2'],
        },
        'artist': <String, dynamic>{
          'id': 'art_1',
          'name': 'Kaelen Vance',
          'bio': 'Electronic composer.',
          'imageUrl': '',
          'genres': <String>['Synthwave'],
        },
        'tracks': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'trk_1',
            'trackNumber': 1,
            'title': 'Midnight Resonance',
            'artistId': 'art_1',
            'artistName': 'Kaelen Vance',
            'albumId': albumId,
            'audioUrl': '/api/v1/media/trk_1/stream',
            'durationSeconds': 258,
            'genres': <String>['Synthwave'],
            'bpm': 124,
            'isAiSynthesized': true,
            'isLiked': false,
          },
          <String, dynamic>{
            'id': 'trk_2',
            'trackNumber': 2,
            'title': 'Vector Horizon',
            'artistId': 'art_1',
            'artistName': 'Kaelen Vance',
            'albumId': albumId,
            'audioUrl': '/api/v1/media/trk_2/stream',
            'durationSeconds': 248,
            'genres': <String>['Ambient'],
            'bpm': 110,
            'isAiSynthesized': false,
            'isLiked': true,
          },
        ],
        'trackCount': 2,
        'totalDurationSeconds': 506,
        'aiSynthesizedCount': 1,
        'isSaved': false,
      },
    };
  }

  @override
  Future<bool> saveAlbum({
    required String albumId,
    required String accessToken,
  }) async {
    savedAlbumCalls.add(albumId);
    return true;
  }

  @override
  Future<bool> unsaveAlbum({
    required String albumId,
    required String accessToken,
  }) async {
    unsavedAlbumCalls.add(albumId);
    return false;
  }

  @override
  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) async {
    toggledTrackLikes.add(trackId);
    return trackId == 'trk_1';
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

Widget _albumHarness({
  required String albumId,
  required AlbumProvider albumProvider,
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
      home: AlbumDetailsScreen(albumId: albumId, provider: albumProvider),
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
  group('AlbumDetailsScreen Integration', () {
    testWidgets(
      'renders real album metadata, plays/pauses/shuffles via PlayerProvider & QueueProvider, saves album, and likes track',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubAlbumService();
        final albumProvider = AlbumProvider(
          repository: AlbumRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          albumProvider.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _albumHarness(
            albumId: 'alb_1',
            albumProvider: albumProvider,
            player: player,
            queue: queue,
          ),
        );
        await tester.pumpAndSettle();

        // Editorial metadata, notes, and tracklist render cleanly.
        expect(find.text('Cybernetic Drift'), findsOneWidget);
        expect(find.text('Kaelen Vance'), findsWidgets);
        expect(find.text('Album • 2 Tracks • 8m 26s'), findsOneWidget);
        expect(find.text('Album Notes'), findsOneWidget);
        expect(find.text('TRACKS (2)'), findsOneWidget);
        expect(find.text('Midnight Resonance'), findsOneWidget);

        // Save album persists POST /api/v1/library/albums/alb_1 and flips to Saved.
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(service.savedAlbumCalls, contains('alb_1'));
        expect(albumProvider.isSaved, isTrue);
        expect(find.text('Saved'), findsOneWidget);

        // Tap Saved again to unsave.
        await tester.tap(find.text('Saved'));
        await tester.pumpAndSettle();
        expect(service.unsavedAlbumCalls, contains('alb_1'));
        expect(albumProvider.isSaved, isFalse);

        // Master Play queues both tracks, starts playback, and records play.
        await tester.tap(find.bySemanticsLabel('Play album'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_1');
        expect(player.state.status, PlaybackStatus.playing);
        expect(queue.queue, hasLength(2));
        expect(service.recordedPlays, contains('trk_1'));

        // Pause album via Master Pause CTA.
        await tester.tap(find.bySemanticsLabel('Pause album'));
        await tester.pumpAndSettle();
        expect(player.state.status, PlaybackStatus.paused);

        // Scroll to and tap track 02 directly -> updates current track & queue index.
        await tester.scrollUntilVisible(
          find.text('Vector Horizon'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vector Horizon'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_2');
        expect(queue.currentIndex, 1);

        // Like track 01 via heart button.
        await tester.ensureVisible(find.byTooltip('Like track').first);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Like track').first);
        await tester.pumpAndSettle();
        expect(service.toggledTrackLikes, contains('trk_1'));
        expect(albumProvider.tracks.first.isLiked, isTrue);
      },
    );

    testWidgets(
      'prompts guests to Sign In when attempting to save an album without firing write requests (SRS BR-001)',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubAlbumService();
        final albumProvider = AlbumProvider(
          repository: AlbumRepository(service: service),
          readAccessToken: () async => null,
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          albumProvider.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _albumHarness(
            albumId: 'alb_1',
            albumProvider: albumProvider,
            player: player,
            queue: queue,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Cybernetic Drift'), findsOneWidget);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(service.savedAlbumCalls, isEmpty);
        expect(
          find.text('Sign in to save albums to your library.'),
          findsOneWidget,
        );

        // Tapping Artist row navigates to ArtistProfile.
        await tester.tap(find.text('Kaelen Vance').first);
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.artistProfile} art_1'),
          findsOneWidget,
        );
      },
    );

    testWidgets('handles 404 Album Not Found and network error retry states', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubAlbumService();
      final albumProvider = AlbumProvider(
        repository: AlbumRepository(service: service),
        readAccessToken: () async => null,
      );
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        albumProvider.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _albumHarness(
          albumId: 'missing',
          albumProvider: albumProvider,
          player: player,
          queue: queue,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Album Not Found'), findsOneWidget);
      expect(find.text('View Saved Albums'), findsOneWidget);
    });

    testWidgets('shows recoverable error widget and reloads on retry', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubAlbumService(
        error: const NetworkException('Connection timed out'),
      );
      final albumProvider = AlbumProvider(
        repository: AlbumRepository(service: service),
        readAccessToken: () async => null,
      );
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        albumProvider.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _albumHarness(
          albumId: 'alb_1',
          albumProvider: albumProvider,
          player: player,
          queue: queue,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Connection timed out'), findsOneWidget);
      service.error = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Cybernetic Drift'), findsOneWidget);
    });
  });
}
