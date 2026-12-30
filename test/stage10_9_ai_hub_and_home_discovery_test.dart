import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_response_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/chat_message_model.dart';
import 'package:cadence_ai/features/ai_assistant/providers/assistant_provider.dart';
import 'package:cadence_ai/features/ai_assistant/repositories/assistant_repository.dart';
import 'package:cadence_ai/features/home/providers/home_provider.dart';
import 'package:cadence_ai/features/home/repositories/home_repository.dart';
import 'package:cadence_ai/features/home/screens/home_screen.dart';
import 'package:cadence_ai/features/home/services/home_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/online_music/models/online_track_model.dart';
import 'package:cadence_ai/features/online_music/providers/online_music_provider.dart';
import 'package:cadence_ai/features/online_music/services/online_music_service.dart';
import 'package:cadence_ai/features/playlists/models/playlist_model.dart';
import 'package:cadence_ai/features/playlists/providers/playlist_provider.dart';
import 'package:cadence_ai/features/playlists/repositories/playlist_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _EmptyBackendHomeService extends HomeService {
  @override
  Future<Map<String, dynamic>> fetchHomeFeed({
    String? category,
    String? accessToken,
  }) async {
    return const <String, dynamic>{
      'success': true,
      'data': <String, dynamic>{
        'activeCategory': 'All',
        'categories': <String>['All', 'Focus & Flow'],
        'featured': null,
        'recentlyPlayed': <Object>[],
        'recommended': <Object>[],
        'trending': <Object>[],
        'sections': <Object>[],
      },
    };
  }
}

class _FakeOnlineMusicService extends OnlineMusicService {
  _FakeOnlineMusicService({
    this.failAudius = false,
    this.failJamendo = false,
  });

  final bool failAudius;
  final bool failJamendo;

  @override
  Future<OnlineTrackPageResult> getAudiusTrendingTracks({
    int limit = 20,
    int offset = 0,
    String time = 'week',
    String? genre,
  }) async {
    if (failAudius) {
      throw const NetworkException('Audius temporarily unavailable');
    }
    return const OnlineTrackPageResult(
      tracks: <OnlineTrackModel>[
        OnlineTrackModel(
          id: 'ANM13',
          name: 'Bombay Sunset',
          artistName: 'PARTYPREET',
          audioUrl: '/api/v1/music/online/audius/tracks/ANM13/stream',
          durationSeconds: 150,
          source: 'audius',
        ),
      ],
    );
  }

  @override
  Future<OnlineTrackPageResult> getTrendingTracks({
    int limit = 20,
    int offset = 0,
    String order = 'popularity_week',
  }) async {
    if (failJamendo) {
      throw const NetworkException('Jamendo temporarily unavailable');
    }
    return const OnlineTrackPageResult(
      tracks: <OnlineTrackModel>[
        OnlineTrackModel(
          id: '1087506',
          name: 'Bollywood Chillout Mix',
          artistName: 'Hasenchat',
          audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=1087506&format=mp32',
          durationSeconds: 210,
          source: 'jamendo',
        ),
      ],
    );
  }

  @override
  Future<List<OnlineGenreModel>> getGenres() async => const <OnlineGenreModel>[];

  @override
  Future<OnlineArtistPageResult> getPopularArtists({
    int limit = 12,
    int offset = 0,
    String order = 'popularity_week',
  }) async => const OnlineArtistPageResult();

  @override
  Future<OnlineAlbumPageResult> getFeaturedAlbums({
    int limit = 12,
    int offset = 0,
    String order = 'popularity_week',
  }) async => const OnlineAlbumPageResult();
}

class _FakePlaylistRepository extends PlaylistRepository {
  @override
  Future<PlaylistsHubPayload> fetchPlaylistsHub({
    PlaylistsFilter filter = PlaylistsFilter.all,
    PlaylistsSort sort = PlaylistsSort.recent,
    String query = '',
    int limit = 50,
    String? accessToken,
  }) async {
    return PlaylistsHubPayload.fromMap(<String, dynamic>{
      'isAuthenticated': true,
      'playlists': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'pl_1',
          'ownerId': 'user_1',
          'title': 'Late Night Bollywood',
          'trackCount': 12,
        },
      ],
    });
  }
}

class _FlakyAssistantRepository extends AssistantRepository {
  int callCount = 0;
  bool failSecondCall = true;
  final List<String?> capturedIdempotencyKeys = <String?>[];

  @override
  Future<AssistantResponseModel> askAssistant(
    String prompt, {
    String? accessToken,
    String? conversationId,
    String? idempotencyKey,
    Map<String, dynamic>? playbackContext,
  }) async {
    callCount++;
    capturedIdempotencyKeys.add(idempotencyKey);
    if (failSecondCall && callCount == 2) {
      throw const NetworkException('Temporary connection issue');
    }
    return AssistantResponseModel(
      replyText: 'Reply #$callCount for "$prompt"',
      userMessage: ChatMessageModel(
        id: 'u_$callCount',
        content: prompt,
        isUser: true,
        timestamp: DateTime.now(),
      ),
      assistantMessage: ChatMessageModel(
        id: 'a_$callCount',
        content: 'Reply #$callCount for "$prompt"',
        isUser: false,
        timestamp: DateTime.now(),
      ),
    );
  }
}

void main() {
  group('Stage 10.9 — AI Hub Consecutive Messages & Retry Safety', () {
    test('retry after temporary failure preserves idempotency key and does not duplicate user message', () async {
      final repo = _FlakyAssistantRepository();
      final provider = AssistantProvider(
        repository: repo,
        readAccessToken: () async => 'jwt.token',
      );
      addTearDown(provider.dispose);

      // Turn 1 succeeds
      final ok1 = await provider.sendPrompt('Hello!');
      expect(ok1, isTrue);
      expect(provider.messages.where((m) => m.isUser), hasLength(1));

      // Turn 2 fails temporarily
      final ok2 = await provider.sendPrompt('Recommend Bollywood tracks');
      expect(ok2, isFalse);
      final errorMsg = provider.messages.last;
      expect(errorMsg.isError, isTrue);
      expect(provider.messages.where((m) => m.isUser), hasLength(2));

      // Retry Turn 2 -> succeeds, reuses idempotency key, does NOT duplicate user bubble
      final okRetry = await provider.retryFailedMessage(errorMsg);
      expect(okRetry, isTrue);
      expect(provider.messages.where((m) => m.isUser), hasLength(2));
      expect(provider.messages.where((m) => m.isError), isEmpty);
      expect(repo.capturedIdempotencyKeys[1], repo.capturedIdempotencyKeys[2]);
    });
  });

  group('Stage 10.9 — Home Screen Multi-Provider Discovery', () {
    testWidgets(
      'populates all 5 discovery sections when MongoDB home feed is empty and plays Audius track',
      (tester) async {
        tester.view.physicalSize = const Size(393, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final home = HomeProvider(
          repository: HomeRepository(service: _EmptyBackendHomeService()),
        );
        final online = OnlineMusicProvider(service: _FakeOnlineMusicService());
        final playlists = PlaylistProvider(
          repository: _FakePlaylistRepository(),
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          home.dispose();
          online.dispose();
          playlists.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<OnlineMusicProvider>.value(value: online),
              ChangeNotifierProvider<PlaylistProvider>.value(value: playlists),
              ChangeNotifierProvider<PlayerProvider>.value(value: player),
              ChangeNotifierProvider<QueueProvider>.value(value: queue),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: HomeScreen(provider: home),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Must NOT show "No tracks in All" when discovery providers are mounted
        expect(find.text('No tracks in All'), findsNothing);
        expect(find.text('Recently Played'), findsOneWidget);
        expect(find.text('Made For You'), findsOneWidget);
        expect(find.text('Trending Music'), findsOneWidget);
        expect(find.text('Bombay Sunset'), findsOneWidget);
        expect(find.text('Bollywood Chillout Mix'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Your Playlists'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(find.text('You May Like'), findsOneWidget);
        expect(find.text('Your Playlists'), findsOneWidget);
        expect(find.text('Late Night Bollywood'), findsOneWidget);
      },
    );

    testWidgets(
      'Jamendo trending still loads when Audius trending fails',
      (tester) async {
        tester.view.physicalSize = const Size(393, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final home = HomeProvider(
          repository: HomeRepository(service: _EmptyBackendHomeService()),
        );
        final online = OnlineMusicProvider(
          service: _FakeOnlineMusicService(failAudius: true),
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          home.dispose();
          online.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<OnlineMusicProvider>.value(value: online),
              ChangeNotifierProvider<PlayerProvider>.value(value: player),
              ChangeNotifierProvider<QueueProvider>.value(value: queue),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: HomeScreen(provider: home),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Trending Music'), findsOneWidget);
        expect(find.text('Bollywood Chillout Mix'), findsOneWidget);
      },
    );

    testWidgets(
      'Audius trending still loads when Jamendo trending fails',
      (tester) async {
        tester.view.physicalSize = const Size(393, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final home = HomeProvider(
          repository: HomeRepository(service: _EmptyBackendHomeService()),
        );
        final online = OnlineMusicProvider(
          service: _FakeOnlineMusicService(failJamendo: true),
        );
        final player = PlayerProvider();
        final queue = QueueProvider();
        addTearDown(() {
          home.dispose();
          online.dispose();
          player.dispose();
          queue.dispose();
        });

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<OnlineMusicProvider>.value(value: online),
              ChangeNotifierProvider<PlayerProvider>.value(value: player),
              ChangeNotifierProvider<QueueProvider>.value(value: queue),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: HomeScreen(provider: home),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Trending Music'), findsOneWidget);
        expect(find.text('Bombay Sunset'), findsOneWidget);
      },
    );
  });
}
