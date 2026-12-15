import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/constants/app_constants.dart';
import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/audio_settings/providers/audio_settings_provider.dart';
import 'package:cadence_ai/features/authentication/models/user_model.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/downloads/providers/download_provider.dart';
import 'package:cadence_ai/features/settings/providers/settings_provider.dart';
import 'package:cadence_ai/features/settings/repositories/settings_repository.dart';
import 'package:cadence_ai/features/settings/screens/settings_screen.dart';
import 'package:cadence_ai/features/settings/services/settings_service.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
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

  testWidgets(
    'loads backend preferences, filters via search, syncs toggles & language, navigates, and signs out',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final serverState = <String, Object?>{
        'userId': 'usr_77',
        'darkMode': true,
        'preferredLanguage': 'en',
        'pushNotificationsEnabled': true,
        'dataSaverMode': false,
        'wifiOnlyDownloads': true,
        'aiCopilotEnabled': true,
      };
      final patchPayloads = <Map<String, dynamic>>[];

      late HttpServer server;
      await tester.runAsync(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest request) async {
          if (request.uri.path == '/api/v1/users/me/preferences' &&
              request.method == 'GET') {
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': serverState,
                }),
              );
            await request.response.close();
          } else if (request.uri.path == '/api/v1/users/me/preferences' &&
              request.method == 'PATCH') {
            final raw = await utf8.decoder.bind(request).join();
            final decoded = jsonDecode(raw) as Map<String, dynamic>;
            patchPayloads.add(decoded);
            serverState.addAll(decoded);
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': serverState,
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
      final settingsProvider = SettingsProvider(
        repository: SettingsRepository(
          service: SettingsService(
            apiClient: ApiClient(baseUrl: baseUrl, httpClient: httpClient),
          ),
        ),
        readAccessToken: () async => 'jwt_settings_77',
      );
      final authRepo = _TestAuthRepository(
        initialUser: const UserModel(
          id: 'usr_77',
          email: 'zara@cadence.ai',
          displayName: 'Zara Khan',
          isEmailVerified: true,
        ),
        token: 'jwt_settings_77',
      );
      final authProvider = AuthProvider(repository: authRepo);
      final audioProvider = AudioSettingsProvider();
      final downloadProvider = DownloadProvider();
      final pushedRoutes = <String>[];

      addTearDown(() async {
        httpClient.close(force: true);
        await server.close(force: true);
        settingsProvider.dispose();
        authProvider.dispose();
        audioProvider.dispose();
        downloadProvider.dispose();
        await authRepo.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: SettingsScreen(
            settingsProvider: settingsProvider,
            authProvider: authProvider,
            audioSettingsProvider: audioProvider,
            downloadProvider: downloadProvider,
          ),
          onGenerateRoute: (settings) {
            pushedRoutes.add(settings.name ?? '');
            return MaterialPageRoute<void>(
              builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
            );
          },
        ),
      );

      await pumpHttpUntil(tester, () => settingsProvider.isSyncedWithBackend);

      // Real user & truthful app info (zero Stitch hallucinations)
      expect(find.text('Zara Khan'), findsOneWidget);
      expect(find.textContaining('Elena Rostova'), findsNothing);
      expect(find.textContaining('Chord Mojo'), findsNothing);
      expect(find.textContaining('72 BPM'), findsNothing);
      expect(find.textContaining('4.9.2'), findsNothing);

      // Search filter test
      await tester.enterText(
        find.byKey(const Key('settings_search_input')),
        'privacy',
      );
      await tester.pump();
      expect(find.byKey(const Key('settings_tile_privacy')), findsOneWidget);
      expect(
        find.byKey(const Key('settings_tile_audio_quality')),
        findsNothing,
      );

      // Empty search state test
      await tester.enterText(
        find.byKey(const Key('settings_search_input')),
        'xyznonexistent',
      );
      await tester.pump();
      expect(find.text('No matching settings'), findsOneWidget);

      // Clear search
      await tester.tap(find.byKey(const Key('settings_search_clear_button')));
      await tester.pump();
      expect(
        find.byKey(const Key('settings_tile_audio_quality')),
        findsOneWidget,
      );

      // Toggle Data Saver Mode -> PATCH /api/v1/users/me/preferences
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_switch_data_saver')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('settings_switch_data_saver')));
      await pumpHttpUntil(
        tester,
        () =>
            !settingsProvider.isSyncing &&
            patchPayloads.any((p) => p['dataSaverMode'] == true),
      );
      expect(patchPayloads.any((p) => p['dataSaverMode'] == true), isTrue);

      // Verify real app version
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_tile_version')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('${AppConstants.appName} v${AppConstants.appVersion}'),
        findsOneWidget,
      );

      // Change Language -> Urdu -> PATCH /api/v1/users/me/preferences
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_tile_language')),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(
        find.byKey(const Key('settings_tile_language')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_tile_language')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_language_option_ur')));
      await pumpHttpUntil(
        tester,
        () =>
            !settingsProvider.isSyncing &&
            patchPayloads.any((p) => p['preferredLanguage'] == 'ur'),
      );
      expect(settingsProvider.settings.preferredLanguage, MusicLanguage.urdu);
      expect(patchPayloads.any((p) => p['preferredLanguage'] == 'ur'), isTrue);

      // Navigate to Privacy Settings
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_tile_privacy')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('settings_tile_privacy')));
      await tester.pumpAndSettle();
      expect(pushedRoutes, contains(RouteNames.privacySettings));

      // Pop back and test Log Out flow
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_logout_button')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('settings_logout_button')));
      await tester.pumpAndSettle();
      expect(find.text('Log out of Cadence AI?'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Log Out'),
        ),
      );
      await tester.pumpAndSettle();
      expect(authRepo.signedOutCalled, isTrue);
      expect(pushedRoutes, contains(RouteNames.signIn));

      httpClient.close(force: true);
    },
  );
}
