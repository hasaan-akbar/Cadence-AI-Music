import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/audio_settings/models/audio_settings_model.dart';
import 'package:cadence_ai/features/audio_settings/providers/audio_settings_provider.dart';
import 'package:cadence_ai/features/authentication/models/user_model.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/downloads/providers/download_provider.dart';
import 'package:cadence_ai/features/profile/providers/profile_provider.dart';
import 'package:cadence_ai/features/profile/repositories/profile_repository.dart';
import 'package:cadence_ai/features/profile/screens/profile_screen.dart';
import 'package:cadence_ai/features/profile/services/profile_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestAuthRepository extends AuthRepository {
  _TestAuthRepository({this.initialUser, this.token});

  final UserModel? initialUser;
  String? token;
  bool signedOutCalled = false;
  final StreamController<UserModel?> _controller =
      StreamController<UserModel?>.broadcast();

  @override
  Stream<UserModel?> get authStateChanges async* {
    yield initialUser;
    yield* _controller.stream;
  }

  @override
  Future<String?> getAccessToken() async => token;

  @override
  Future<void> signOut() async {
    signedOutCalled = true;
    token = null;
    _controller.add(null);
  }

  Future<void> dispose() => _controller.close();
}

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

  Widget buildApp({
    required ProfileProvider profileProvider,
    AuthProvider? authProvider,
    DownloadProvider? downloadProvider,
    AudioSettingsProvider? audioSettingsProvider,
    List<String>? pushedRoutes,
  }) {
    return MaterialApp(
      theme: AppTheme.darkTheme,
      home: ProfileScreen(
        profileProvider: profileProvider,
        authProvider: authProvider,
        downloadProvider: downloadProvider,
        audioSettingsProvider: audioSettingsProvider,
      ),
      onGenerateRoute: (settings) {
        final routeName = settings.name ?? '';
        pushedRoutes?.add(
          settings.arguments != null
              ? '$routeName:${settings.arguments}'
              : routeName,
        );
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => Scaffold(body: Text('ROUTE $routeName')),
        );
      },
    );
  }

  testWidgets(
    'guest state shows Sign In gate with zero hardcoded user personas',
    (tester) async {
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final profileProvider = ProfileProvider(
        readAccessToken: () async => null,
      );
      addTearDown(profileProvider.dispose);

      await tester.pumpWidget(buildApp(profileProvider: profileProvider));
      await tester.pumpAndSettle();

      expect(find.text('Sign in to your Cadence profile'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Create Account'), findsOneWidget);
      // Zero Stitch mock strings
      expect(find.textContaining('Elena Rostova'), findsNothing);
      expect(find.textContaining('Chord Hugo'), findsNothing);
      expect(find.textContaining('12.8k'), findsNothing);
    },
  );

  testWidgets(
    'authenticated profile loads real backend data, switches tabs, and signs out',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      String? capturedAuthHeader;
      late HttpServer server;
      await tester.runAsync(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest request) async {
          capturedAuthHeader = request.headers.value('authorization');
          if (request.uri.path == '/api/v1/users/me' &&
              request.method == 'GET') {
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'userId': 'usr_42',
                    'email': 'maya.chen@cadence.ai',
                    'displayName': 'Maya Chen',
                    'handle': 'maya.chen',
                    'bio': 'Curating ambient & modular synth playlists.',
                    'isEmailVerified': true,
                    'planLabel': 'Free Listener',
                    'favoriteGenres': <String>['Ambient', 'IDM', 'Synthwave'],
                    'createdAt': '2025-10-01T00:00:00.000Z',
                    'stats': <String, Object?>{
                      'playlistsCount': 7,
                      'likedTracksCount': 34,
                      'followedArtistsCount': 9,
                      'savedAlbumsCount': 4,
                      'aiTasksCount': 3,
                      'totalPlaysCount': 58,
                      'totalMinutesListened': 210,
                    },
                    'playlists': <Map<String, Object?>>[
                      <String, Object?>{
                        'id': 'pl_ambient_1',
                        'title': 'Modular Drift',
                        'trackCount': 14,
                        'visibility': 'private',
                        'isAiGenerated': false,
                      },
                    ],
                    'recentActivity': <Map<String, Object?>>[
                      <String, Object?>{
                        'id': 'ai_task_1',
                        'kind': 'ai_studio',
                        'title': 'Warm tape pad progression',
                        'subtitle': 'generation • completed',
                        'timestamp': DateTime.now()
                            .toUtc()
                            .subtract(const Duration(minutes: 15))
                            .toIso8601String(),
                      },
                    ],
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

      final httpClient = HttpClient();
      final baseUrl = 'http://${server.address.host}:${server.port}';
      final profileProvider = ProfileProvider(
        repository: ProfileRepository(
          service: ProfileService(
            apiClient: ApiClient(baseUrl: baseUrl, httpClient: httpClient),
          ),
        ),
        readAccessToken: () async => 'jwt_real_token_42',
      );

      final authRepo = _TestAuthRepository(
        initialUser: const UserModel(
          id: 'usr_42',
          email: 'maya.chen@cadence.ai',
          displayName: 'Maya Chen',
        ),
        token: 'jwt_real_token_42',
      );
      final authProvider = AuthProvider(repository: authRepo);
      final audioProvider = AudioSettingsProvider();
      final downloadProvider = DownloadProvider();
      final pushedRoutes = <String>[];

      addTearDown(() async {
        httpClient.close(force: true);
        await server.close(force: true);
        profileProvider.dispose();
        authProvider.dispose();
        audioProvider.dispose();
        downloadProvider.dispose();
        await authRepo.dispose();
      });

      await tester.pumpWidget(
        buildApp(
          profileProvider: profileProvider,
          authProvider: authProvider,
          audioSettingsProvider: audioProvider,
          downloadProvider: downloadProvider,
          pushedRoutes: pushedRoutes,
        ),
      );

      await pumpHttpUntil(tester, () => profileProvider.profile != null);

      expect(capturedAuthHeader, 'Bearer jwt_real_token_42');
      expect(find.text('Maya Chen'), findsOneWidget);
      expect(find.text('@maya.chen'), findsOneWidget);
      expect(find.text('maya.chen@cadence.ai'), findsOneWidget);
      expect(find.text('FREE LISTENER'), findsOneWidget);
      expect(
        find.text('Curating ambient & modular synth playlists.'),
        findsOneWidget,
      );
      expect(find.text('7'), findsOneWidget);
      expect(find.text('34'), findsOneWidget);
      expect(find.text('9'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('3h 30m listened'), findsOneWidget);
      expect(find.text('Ambient'), findsOneWidget);

      // Verify zero Stitch hardcoded data leaked
      expect(find.textContaining('Elena Rostova'), findsNothing);
      expect(find.textContaining('Chord Hugo'), findsNothing);

      // Switch to Playlists tab and tap playlist row
      await tester.scrollUntilVisible(
        find.text('Playlists (1)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Playlists (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Modular Drift'), findsOneWidget);

      // Switch to Activity tab
      await tester.tap(find.text('Activity (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Warm tape pad progression'), findsOneWidget);

      // Verify live AudioSettingsProvider subtitle
      await tester.scrollUntilVisible(
        find.text('Audio Engine & Quality'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining(AudioQualityTier.high.title), findsOneWidget);

      // Scroll to Sign Out, confirm dialog, verify signOut() & navigation
      await tester.scrollUntilVisible(
        find.text('Sign Out'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Sign Out'));
      await tester.pumpAndSettle();

      expect(find.text('Sign out of Cadence AI?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Sign Out'));
      await tester.pumpAndSettle();

      expect(authRepo.signedOutCalled, isTrue);
      expect(profileProvider.profile, isNull);
      expect(pushedRoutes, contains(RouteNames.signIn));

      httpClient.close(force: true);
    },
  );

  testWidgets('401 response clears profile and displays session expired gate', (
    tester,
  ) async {
    HttpOverrides.global = null;
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    late HttpServer server;
    await tester.runAsync(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest request) async {
        request.response
          ..statusCode = 401
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(<String, Object?>{
              'success': false,
              'error': <String, Object?>{'message': 'Token expired.'},
            }),
          );
        await request.response.close();
      });
    });

    final httpClient = HttpClient();
    final baseUrl = 'http://${server.address.host}:${server.port}';
    final profileProvider = ProfileProvider(
      repository: ProfileRepository(
        service: ProfileService(
          apiClient: ApiClient(baseUrl: baseUrl, httpClient: httpClient),
        ),
      ),
      readAccessToken: () async => 'expired_jwt',
    );

    addTearDown(() async {
      httpClient.close(force: true);
      await server.close(force: true);
      profileProvider.dispose();
    });

    await tester.pumpWidget(buildApp(profileProvider: profileProvider));
    await pumpHttpUntil(tester, () => profileProvider.isSessionExpired);

    expect(find.text('Your session expired'), findsOneWidget);
    expect(profileProvider.profile, isNull);

    httpClient.close(force: true);
  });
}
