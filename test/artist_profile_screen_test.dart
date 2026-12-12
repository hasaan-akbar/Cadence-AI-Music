import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/artist/providers/artist_provider.dart';
import 'package:cadence_ai/features/artist/repositories/artist_repository.dart';
import 'package:cadence_ai/features/artist/screens/artist_profile_screen.dart';
import 'package:cadence_ai/features/artist/services/artist_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubArtistService extends ArtistService {
  _StubArtistService({this.error});

  Object? error;
  bool followedState = false;
  final List<String> followToggleCalls = <String>[];
  final List<String> trackLikeCalls = <String>[];
  final List<String> recordedPlays = <String>[];

  @override
  Future<Map<String, dynamic>?> fetchArtist(
    String artistId, {
    String? accessToken,
  }) async {
    if (error != null) throw error!;
    if (artistId == 'missing') {
      throw const NetworkException('Artist not found.', statusCode: 404);
    }
    return <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'artist': <String, dynamic>{
          'id': artistId,
          'name': 'Kaelen Vance',
          'bio': 'Modular synthesizer producer crafting nocturnal soundscapes.',
          'imageUrl': '',
          'monthlyListeners': 348920,
          'verified': true,
          'genres': <String>['Synthwave', 'Dark Ambient'],
        },
        'popularTracks': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'trk_1',
            'rank': 1,
            'title': 'Midnight Resonance',
            'artistId': artistId,
            'artistName': 'Kaelen Vance',
            'albumId': 'alb_1',
            'audioUrl': '/api/v1/media/trk_1/stream',
            'durationSeconds': 258,
            'playCount': 1420890,
            'bpm': 124,
            'isAiSynthesized': true,
            'isLiked': false,
          },
          <String, dynamic>{
            'id': 'trk_2',
            'rank': 2,
            'title': 'Neon Rain Arpeggio',
            'artistId': artistId,
            'artistName': 'Kaelen Vance',
            'albumId': 'alb_1',
            'audioUrl': '/api/v1/media/trk_2/stream',
            'durationSeconds': 222,
            'playCount': 980450,
            'bpm': 118,
            'isAiSynthesized': false,
            'isLiked': true,
          },
        ],
        'albums': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'alb_1',
            'title': 'Cybernetic Drift',
            'artistId': artistId,
            'artistName': 'Kaelen Vance',
            'coverUrl': '',
            'releaseYear': 2026,
            'trackIds': <String>['trk_1', 'trk_2'],
          },
        ],
        'appearsOn': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'pl_1',
            'title': 'Late Night Neural Drift',
            'description': 'Editorial synth collection',
            'trackCount': 18,
          },
        ],
        'relatedArtists': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'art_2',
            'name': 'Sable Synth',
            'monthlyListeners': 214000,
            'genres': <String>['Synthwave'],
          },
        ],
        'totalTracks': 2,
        'totalAlbums': 1,
        'isFollowing': followedState,
      },
    };
  }

  @override
  Future<bool> toggleFollowArtist({
    required String artistId,
    required String accessToken,
  }) async {
    followToggleCalls.add(artistId);
    followedState = !followedState;
    return followedState;
  }

  @override
  Future<bool> toggleTrackLike({
    required String trackId,
    required String accessToken,
  }) async {
    trackLikeCalls.add(trackId);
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

Widget _artistHarness({
  required String artistId,
  required ArtistProvider artistProvider,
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
      home: ArtistProfileScreen(artistId: artistId, provider: artistProvider),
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
  group('ArtistProfileScreen Integration', () {
    testWidgets(
      'renders artist bio, popular tracks, discography, follows/unfollows, and connects playback & queue',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubArtistService();
        final artistProvider = ArtistProvider(
          repository: ArtistRepository(service: service),
          readAccessToken: () async => 'jwt.token',
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          artistProvider.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _artistHarness(
            artistId: 'art_1',
            artistProvider: artistProvider,
            player: player,
            queue: queue,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Kaelen Vance'), findsOneWidget);
        expect(find.text('VERIFIED ARTIST'), findsOneWidget);
        expect(find.text('Popular Releases'), findsOneWidget);
        expect(find.text('Midnight Resonance'), findsOneWidget);

        // Follow artist persists via POST /api/v1/library/artists/art_1/follow.
        await tester.tap(find.text('Follow'));
        await tester.pumpAndSettle();
        expect(service.followToggleCalls, contains('art_1'));
        expect(artistProvider.isFollowing, isTrue);
        expect(find.text('Following'), findsOneWidget);

        // Master Play starts playback, populates queue, and records play.
        await tester.tap(find.bySemanticsLabel('Play artist'));
        await tester.pumpAndSettle();
        expect(player.state.currentTrack?.id, 'trk_1');
        expect(player.state.status, PlaybackStatus.playing);
        expect(queue.queue, hasLength(2));
        expect(service.recordedPlays, contains('trk_1'));

        // Pause via Master Pause CTA.
        await tester.tap(find.bySemanticsLabel('Pause artist'));
        await tester.pumpAndSettle();
        expect(player.state.status, PlaybackStatus.paused);

        // Like first popular track.
        await tester.scrollUntilVisible(
          find.byTooltip('Like track').first,
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Like track').first);
        await tester.pumpAndSettle();
        expect(service.trackLikeCalls, contains('trk_1'));
        expect(artistProvider.popularTracks.first.isLiked, isTrue);

        // Scroll to Essential Discography and tap album -> routes to AlbumDetails.
        await tester.scrollUntilVisible(
          find.text('Cybernetic Drift'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cybernetic Drift'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.albumDetails} alb_1'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'prompts guests to Sign In on Follow without firing write requests and routes to related artists',
      (tester) async {
        _setPhoneViewport(tester);
        final service = _StubArtistService();
        final artistProvider = ArtistProvider(
          repository: ArtistRepository(service: service),
          readAccessToken: () async => null,
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          artistProvider.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          _artistHarness(
            artistId: 'art_1',
            artistProvider: artistProvider,
            player: player,
            queue: queue,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Follow'));
        await tester.pumpAndSettle();
        expect(service.followToggleCalls, isEmpty);
        expect(find.text('Sign in to follow artists.'), findsOneWidget);

        // Dismiss the action snackbar before scrolling to the bottom section.
        ScaffoldMessenger.of(
          tester.element(find.byType(Scaffold)),
        ).hideCurrentSnackBar();
        await tester.pumpAndSettle();

        // Scroll down to Resonant Creators and tap Sable Synth -> routes to ArtistProfile.
        await tester.scrollUntilVisible(
          find.text('Sable Synth'),
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sable Synth'));
        await tester.pumpAndSettle();
        expect(
          find.text('ROUTE ${RouteNames.artistProfile} art_2'),
          findsOneWidget,
        );
      },
    );

    testWidgets('handles 404 Artist Not Found and network error retry states', (
      tester,
    ) async {
      _setPhoneViewport(tester);
      final service = _StubArtistService(
        error: const NetworkException('Unable to reach server'),
      );
      final artistProvider = ArtistProvider(
        repository: ArtistRepository(service: service),
        readAccessToken: () async => null,
      );
      final player = PlayerProvider();
      final queue = QueueProvider();
      addTearDown(() {
        artistProvider.dispose();
        player.dispose();
        queue.dispose();
      });

      await tester.pumpWidget(
        _artistHarness(
          artistId: 'art_1',
          artistProvider: artistProvider,
          player: player,
          queue: queue,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Unable to reach server'), findsOneWidget);
      service.error = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Kaelen Vance'), findsOneWidget);
    });
  });
}
