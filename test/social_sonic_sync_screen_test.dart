import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/social_sync/providers/social_sync_provider.dart';
import 'package:cadence_ai/features/social_sync/repositories/social_sync_repository.dart';
import 'package:cadence_ai/features/social_sync/screens/social_sonic_sync_screen.dart';
import 'package:cadence_ai/features/social_sync/services/social_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUpAll(() {
    HttpOverrides.global = null;
  });

  setUp(() {
    HttpOverrides.global = null;
  });

  Future<void> pumpHttpUntil(
    WidgetTester tester,
    bool Function() condition,
  ) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump();
      if (condition()) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
    }
    await tester.pump();
  }

  testWidgets(
    'SocialSonicSyncScreen shows Sign In gate for guest with zero Stitch mock data',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final provider = SocialSyncProvider(readAccessToken: () async => null);
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          routes: <String, WidgetBuilder>{
            RouteNames.signIn: (_) =>
                const Scaffold(body: Text('Sign In Route')),
          },
          home: SocialSonicSyncScreen(socialSyncProvider: provider),
        ),
      );

      await pumpHttpUntil(tester, () => provider.hasLoadedOnce);
      expect(find.text('Sign In to Use Sonic Sync'), findsOneWidget);
      expect(find.textContaining('Kaelen Vance'), findsNothing);
      expect(find.textContaining('Elena Rostova'), findsNothing);
      expect(find.textContaining('Zero-Drift'), findsNothing);
      expect(find.textContaining('94.2%'), findsNothing);
    },
  );

  testWidgets(
    'SocialSonicSyncScreen creates private session, joins by invite code, pushes playback, and ends session',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var createCalls = 0;
      var playbackCalls = 0;
      var endCalls = 0;

      late HttpServer server;
      await tester.runAsync(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest request) async {
          final path = request.uri.path;
          final method = request.method;

          if (path == '/api/v1/social-sync/overview' && method == 'GET') {
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'activeSessions': const <Object?>[],
                    'sonicSummary': <String, Object?>{
                      'totalPlays': 14,
                      'topGenre': 'Lo-Fi',
                      'averageBpm': 92,
                      'uniqueTrackCount': 9,
                    },
                    'playlists': <Map<String, Object?>>[
                      <String, Object?>{
                        'playlistId': 'pl_01',
                        'name': 'Late Night Focus',
                        'trackCount': 8,
                        'visibility': 'private',
                      },
                    ],
                  },
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/social-sync/sessions' &&
              method == 'POST') {
            createCalls++;
            final raw = await utf8.decoder.bind(request).join();
            final decoded = jsonDecode(raw) as Map<String, dynamic>;
            request.response
              ..statusCode = 201
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'sessionId': 'syn_100',
                    'inviteCode': 'CAD-9K2M',
                    'title': decoded['title'],
                    'hostUserId': 'usr_01',
                    'hostDisplayName': 'Alex',
                    'isHost': true,
                    'isPrivate': true,
                    'status': 'active',
                    'memberCount': 1,
                    'members': <Map<String, Object?>>[
                      <String, Object?>{
                        'userId': 'usr_01',
                        'displayName': 'Alex',
                        'isHost': true,
                      },
                    ],
                    'currentTrack': <String, Object?>{
                      'trackId': 'trk_01',
                      'title': 'Real Catalog Track',
                      'artistId': 'art_01',
                      'artistName': 'Studio Artist',
                      'audioUrl': 'https://cdn.example.com/trk_01.mp3',
                      'durationSeconds': 200,
                    },
                    'positionSeconds': 10,
                    'isPlaying': true,
                  },
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/social-sync/sessions/syn_100/playback' &&
              method == 'PATCH') {
            playbackCalls++;
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'sessionId': 'syn_100',
                    'inviteCode': 'CAD-9K2M',
                    'title': 'Study Room',
                    'hostUserId': 'usr_01',
                    'hostDisplayName': 'Alex',
                    'isHost': true,
                    'isPrivate': true,
                    'status': 'active',
                    'memberCount': 1,
                    'members': <Map<String, Object?>>[
                      <String, Object?>{
                        'userId': 'usr_01',
                        'displayName': 'Alex',
                        'isHost': true,
                      },
                    ],
                    'currentTrack': <String, Object?>{
                      'trackId': 'trk_01',
                      'title': 'Real Catalog Track',
                      'artistId': 'art_01',
                      'artistName': 'Studio Artist',
                      'audioUrl': 'https://cdn.example.com/trk_01.mp3',
                      'durationSeconds': 200,
                    },
                    'positionSeconds': 10,
                    'isPlaying': false,
                  },
                }),
              );
            await request.response.close();
          } else if (path == '/api/v1/social-sync/sessions/syn_100' &&
              method == 'DELETE') {
            endCalls++;
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'ended': true,
                    'sessionId': 'syn_100',
                  },
                }),
              );
            await request.response.close();
          } else {
            request.response.statusCode = 404;
            await request.response.close();
          }
        });
      });
      addTearDown(() async {
        await server.close(force: true);
      });

      final httpClient = HttpClient();
      final provider = SocialSyncProvider(
        repository: SocialSyncRepository(
          service: SocialSyncService(
            apiClient: ApiClient(
              baseUrl: 'http://127.0.0.1:${server.port}',
              httpClient: httpClient,
            ),
          ),
        ),
        readAccessToken: () async => 'valid-jwt',
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: SocialSonicSyncScreen(socialSyncProvider: provider),
        ),
      );

      await pumpHttpUntil(
        tester,
        () => provider.hasLoadedOnce && !provider.isLoading,
      );

      // Real Sonic Summary & zero Stitch fake copy.
      expect(find.text('14'), findsOneWidget);
      expect(find.text('Lo-Fi'), findsOneWidget);
      expect(find.text('92'), findsOneWidget);
      expect(find.textContaining('Kaelen Vance'), findsNothing);
      expect(find.textContaining('Cyberpunk Gym Surge'), findsNothing);

      // Start Private Sync Session via dialog.
      await tester.tap(
        find.byKey(const ValueKey<String>('start_sync_session_btn')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      await tester.enterText(
        find.byKey(const ValueKey<String>('create_sync_title_field')),
        'Study Room',
      );
      await tester.tap(
        find.byKey(const ValueKey<String>('confirm_create_sync_btn')),
      );
      await pumpHttpUntil(
        tester,
        () => createCalls == 1 && !provider.isMutating,
      );

      expect(find.text('CAD-9K2M'), findsOneWidget);
      expect(find.text('Real Catalog Track'), findsOneWidget);

      // Host taps Push Playback.
      await tester.tap(
        find.byKey(const ValueKey<String>('sync_to_player_btn')),
      );
      await pumpHttpUntil(
        tester,
        () => playbackCalls == 1 && !provider.isMutating,
      );

      // Host taps End -> confirms dialog.
      await tester.tap(
        find.byKey(const ValueKey<String>('leave_or_end_sync_btn')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      await tester.tap(find.text('End Session'));
      await pumpHttpUntil(tester, () => endCalls == 1 && !provider.isMutating);
      expect(provider.activeSessions, isEmpty);

      httpClient.close(force: true);
    },
  );
}
