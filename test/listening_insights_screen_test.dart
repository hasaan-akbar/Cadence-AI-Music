import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/features/listening_insights/models/listening_insights_model.dart';
import 'package:cadence_ai/features/listening_insights/providers/insights_provider.dart';
import 'package:cadence_ai/features/listening_insights/repositories/insights_repository.dart';
import 'package:cadence_ai/features/listening_insights/screens/listening_insights_screen.dart';
import 'package:cadence_ai/features/listening_insights/services/listening_insights_service.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  late HttpServer server;
  late String baseUrl;
  late List<String> serverCalls;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null;
  });

  setUp(() async {
    HttpOverrides.global = null;
    serverCalls = <String>[];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://${server.address.address}:${server.port}';

    server.listen((HttpRequest req) async {
      final path = req.uri.path;
      final period = req.uri.queryParameters['period'] ?? 'week';
      final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
      serverCalls.add('${req.method} $path?period=$period');

      if (!auth.startsWith('Bearer ')) {
        req.response.statusCode = HttpStatus.unauthorized;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, Object?>{
            'success': false,
            'error': <String, Object?>{
              'code': 'unauthorized',
              'message': 'Authentication required.',
            },
          }),
        );
        await req.response.close();
        return;
      }

      if (auth == 'Bearer empty-user-token' && path == '/api/v1/insights') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'userId': 'usr_empty',
              'period': period,
              'totalSeconds': 0,
              'totalMinutesListened': 0,
              'totalPlays': 0,
              'uniqueTracksCount': 0,
              'uniqueArtistsCount': 0,
              'sessionsCount': 0,
              'activeDaysCount': 0,
              'likedTracksCount': 0,
              'averageBpm': null,
              'discoveryDiversityPercent': 0,
              'peakHour': null,
              'hourlyActivity': List<Map<String, Object?>>.generate(
                24,
                (h) => <String, Object?>{
                  'hour': h,
                  'minutes': 0,
                  'playCount': 0,
                },
              ),
              'dailyActivity': const <Object?>[],
              'topGenres': const <String>[],
              'genreBreakdown': const <Object?>[],
              'topArtistIds': const <String>[],
              'topArtists': const <Object?>[],
              'topTracks': const <Object?>[],
              'promptHighlights': const <Object?>[],
            },
          }),
        );
        await req.response.close();
        return;
      }

      final isMonth = period == 'month';
      final insightsPayload = <String, Object?>{
        'userId': 'usr_demo',
        'period': period,
        'generatedAt': '2026-12-15T12:00:00.000Z',
        'totalSeconds': isMonth ? 5400 : 2100,
        'totalMinutesListened': isMonth ? 90 : 35,
        'totalPlays': isMonth ? 18 : 6,
        'uniqueTracksCount': isMonth ? 12 : 4,
        'uniqueArtistsCount': 2,
        'sessionsCount': isMonth ? 5 : 2,
        'activeDaysCount': isMonth ? 6 : 3,
        'likedTracksCount': 7,
        'averageBpm': isMonth ? 118 : 124,
        'discoveryDiversityPercent': 67,
        'peakHour': 14,
        'hourlyActivity': List<Map<String, Object?>>.generate(
          24,
          (h) => <String, Object?>{
            'hour': h,
            'minutes': h == 14 ? 22 : (h == 9 ? 13 : 0),
            'playCount': h == 14 ? 4 : (h == 9 ? 2 : 0),
            'averageBpm': h == 14 ? 128 : (h == 9 ? 112 : null),
            'topGenre': h == 14 ? 'Synthwave' : (h == 9 ? 'Ambient' : null),
          },
        ),
        'dailyActivity': <Map<String, Object?>>[
          <String, Object?>{
            'date': '2026-12-13',
            'label': 'Sun',
            'minutes': 10,
            'playCount': 2,
          },
          <String, Object?>{
            'date': '2026-12-14',
            'label': 'Mon',
            'minutes': 15,
            'playCount': 2,
          },
          <String, Object?>{
            'date': '2026-12-15',
            'label': 'Tue',
            'minutes': 10,
            'playCount': 2,
          },
        ],
        'topGenres': const <String>['Synthwave', 'Ambient'],
        'genreBreakdown': const <Map<String, Object?>>[
          <String, Object?>{
            'genre': 'Synthwave',
            'minutes': 24,
            'playCount': 4,
            'percentage': 68,
          },
          <String, Object?>{
            'genre': 'Ambient',
            'minutes': 11,
            'playCount': 2,
            'percentage': 32,
          },
        ],
        'topArtistIds': const <String>['art_1', 'art_2'],
        'topArtists': const <Map<String, Object?>>[
          <String, Object?>{
            'artistId': 'art_1',
            'name': 'Kaelen Vance',
            'minutes': 24,
            'playCount': 4,
            'sharePercent': 68,
          },
          <String, Object?>{
            'artistId': 'art_2',
            'name': 'Sable Synth',
            'minutes': 11,
            'playCount': 2,
            'sharePercent': 32,
          },
        ],
        'topTracks': const <Map<String, Object?>>[
          <String, Object?>{
            'trackId': 'trk_1',
            'title': 'Midnight Resonance',
            'artistId': 'art_1',
            'artistName': 'Kaelen Vance',
            'audioUrl': '/api/v1/media/m1/stream',
            'durationSeconds': 240,
            'playCount': 4,
            'minutes': 24,
          },
        ],
        'promptHighlights': const <Map<String, Object?>>[
          <String, Object?>{'label': 'Deep analog synth drive', 'count': 3},
        ],
      };

      if (path == '/api/v1/insights') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': insightsPayload,
          }),
        );
        await req.response.close();
        return;
      }

      if (path == '/api/v1/insights/export') {
        req.response.statusCode = HttpStatus.ok;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          jsonEncode(<String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'exportVersion': '1.0',
              'exportedAt': '2026-12-15T12:00:00.000Z',
              'userId': 'usr_demo',
              'period': period,
              'insights': insightsPayload,
            },
          }),
        );
        await req.response.close();
        return;
      }

      req.response.statusCode = HttpStatus.notFound;
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  InsightsProvider createProvider({
    String? token = 'valid-token',
    HttpClient? httpClient,
  }) {
    final service = ListeningInsightsService(
      apiClient: ApiClient(baseUrl: baseUrl, httpClient: httpClient),
    );
    return InsightsProvider(
      repository: InsightsRepository(service: service),
      readAccessToken: () async => token,
    );
  }

  group('InsightsProvider auth isolation & aggregation state', () {
    test(
      'enforces sign-in gate when unauthenticated and clears on sign-out',
      () async {
        final httpClient = HttpClient();
        final guestProvider = createProvider(
          token: null,
          httpClient: httpClient,
        );
        addTearDown(() {
          httpClient.close(force: true);
          guestProvider.dispose();
        });

        await guestProvider.loadInsights();
        expect(guestProvider.isUnauthenticated, isTrue);
        expect(guestProvider.insights, isNull);
        expect(serverCalls, isEmpty);

        final userProvider = createProvider(
          token: 'valid-token',
          httpClient: httpClient,
        );
        addTearDown(userProvider.dispose);
        await userProvider.loadInsights();
        expect(userProvider.insights?.userId, 'usr_demo');
        expect(userProvider.insights?.totalMinutesListened, 35);

        userProvider.clearForSignOut();
        expect(userProvider.insights, isNull);
        expect(userProvider.isUnauthenticated, isTrue);
      },
    );
  });

  group('ListeningInsightsScreen UI, charts, playback & export', () {
    testWidgets('shows sign-in gate for guests without exposing data', (
      WidgetTester tester,
    ) async {
      final httpClient = HttpClient();
      final provider = createProvider(token: null, httpClient: httpClient);
      addTearDown(() {
        httpClient.close(force: true);
        provider.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(home: ListeningInsightsScreen(provider: provider)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('insights_auth_gate')), findsOneWidget);
      expect(find.text('Sign In for Personal Insights'), findsOneWidget);
      httpClient.close(force: true);
    });

    testWidgets('shows honest empty history state when user has zero plays', (
      WidgetTester tester,
    ) async {
      HttpOverrides.global = null;
      final httpClient = HttpClient();
      final provider = createProvider(
        token: 'empty-user-token',
        httpClient: httpClient,
      );
      addTearDown(() {
        httpClient.close(force: true);
        provider.dispose();
      });

      await tester.runAsync(() => provider.loadInsights());

      await tester.pumpWidget(
        MaterialApp(home: ListeningInsightsScreen(provider: provider)),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('insights_empty_history')), findsOneWidget);
      expect(find.text('No Listening Activity for This Week'), findsOneWidget);
      httpClient.close(force: true);
    });

    testWidgets(
      'renders real statistics, period switch, circadian scrubber, top track play, and JSON export',
      (WidgetTester tester) async {
        HttpOverrides.global = null;
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final httpClient = HttpClient();
        final provider = createProvider(
          token: 'valid-token',
          httpClient: httpClient,
        );
        final queueProvider = QueueProvider();
        final playerProvider = PlayerProvider(queueProvider: queueProvider);
        addTearDown(() {
          httpClient.close(force: true);
          provider.dispose();
          queueProvider.dispose();
          playerProvider.dispose();
        });

        await tester.runAsync(() => provider.loadInsights());

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<InsightsProvider>.value(value: provider),
              ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
              ChangeNotifierProvider<PlayerProvider>.value(
                value: playerProvider,
              ),
            ],
            child: MaterialApp(
              home: ListeningInsightsScreen(
                provider: provider,
                playerProvider: playerProvider,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Real weekly summary stats (zero fake medical/heart-rate claims).
        expect(find.text('35m Total'), findsOneWidget);
        expect(find.text('6 Plays'), findsOneWidget);
        expect(find.text('2 Sessions'), findsOneWidget);
        expect(find.text('124'), findsOneWidget);
        expect(find.text('Heart Rate'), findsNothing);

        // Switch timeframe to This Month -> fetches ?period=month from backend.
        await tester.tap(find.byKey(const Key('insights_period_month')));
        for (
          var i = 0;
          i < 20 && provider.insights?.period != InsightsPeriod.month;
          i++
        ) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        await tester.pumpAndSettle();
        expect(find.text('1h 30m Total'), findsOneWidget);
        expect(find.text('18 Plays'), findsOneWidget);
        expect(serverCalls, contains('GET /api/v1/insights?period=month'));

        // Scroll to Top Artists, Top Tracks, and Prompt Memory.
        await tester.scrollUntilVisible(
          find.byKey(const Key('insights_top_track_trk_1')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Kaelen Vance'), findsWidgets);
        expect(find.text('Midnight Resonance'), findsOneWidget);

        // Tap top track to start playback via PlayerProvider.
        await tester.tap(find.byKey(const Key('insights_top_track_trk_1')));
        await tester.pumpAndSettle();
        expect(playerProvider.state.currentTrack?.id, 'trk_1');

        // Scroll to Export Listening Profile (.json) button and trigger export.
        await tester.scrollUntilVisible(
          find.byKey(const Key('insights_export_json_button')),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -150));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('insights_export_json_button')));
        for (var i = 0; i < 20 && provider.lastExportJson == null; i++) {
          await tester.pump();
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
        }
        await tester.pumpAndSettle();

        expect(find.text('Exported Listening Profile (.json)'), findsOneWidget);
        expect(
          find.byKey(const Key('insights_export_json_preview')),
          findsOneWidget,
        );
        expect(
          serverCalls,
          contains('GET /api/v1/insights/export?period=month'),
        );

        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();
        httpClient.close(force: true);
      },
    );
  });
}
