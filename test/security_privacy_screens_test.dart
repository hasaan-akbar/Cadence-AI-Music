import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/authentication/models/user_model.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/settings/providers/security_provider.dart';
import 'package:cadence_ai/features/settings/providers/settings_provider.dart';
import 'package:cadence_ai/features/settings/repositories/security_repository.dart';
import 'package:cadence_ai/features/settings/repositories/settings_repository.dart';
import 'package:cadence_ai/features/settings/screens/privacy_settings_screen.dart';
import 'package:cadence_ai/features/settings/screens/security_settings_screen.dart';
import 'package:cadence_ai/features/settings/services/security_service.dart';
import 'package:cadence_ai/features/settings/services/settings_service.dart';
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
    'PrivacySettingsScreen syncs privacy toggles via PATCH /api/v1/users/me/preferences and shows SRS §12.2 disclosure',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final prefsState = <String, Object?>{
        'darkMode': true,
        'preferredLanguage': 'en',
        'privateSession': false,
        'personalizationEnabled': true,
        'saveListeningHistory': true,
        'analyticsEnabled': true,
        'aiModelTrainingOptIn': false,
      };
      final patchBodies = <Map<String, dynamic>>[];
      var clearedHistoryCalls = 0;
      var clearedSearchCalls = 0;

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
                  'data': prefsState,
                }),
              );
            await request.response.close();
          } else if (request.uri.path == '/api/v1/users/me/preferences' &&
              request.method == 'PATCH') {
            final raw = await utf8.decoder.bind(request).join();
            final decoded = jsonDecode(raw) as Map<String, dynamic>;
            patchBodies.add(decoded);
            prefsState.addAll(decoded);
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': prefsState,
                }),
              );
            await request.response.close();
          } else if (request.uri.path ==
                  '/api/v1/users/me/privacy/listening-history' &&
              request.method == 'DELETE') {
            clearedHistoryCalls++;
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{'clearedCount': 6},
                }),
              );
            await request.response.close();
          } else if (request.uri.path ==
                  '/api/v1/users/me/privacy/search-history' &&
              request.method == 'DELETE') {
            clearedSearchCalls++;
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{'clearedCount': 3},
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
        readAccessToken: () async => 'jwt_priv_1',
      );
      final pushedRoutes = <String>[];

      addTearDown(() async {
        httpClient.close(force: true);
        await server.close(force: true);
        settingsProvider.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: PrivacySettingsScreen(settingsProvider: settingsProvider),
          onGenerateRoute: (settings) {
            pushedRoutes.add(settings.name ?? '');
            return MaterialPageRoute<void>(
              builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
            );
          },
        ),
      );

      await pumpHttpUntil(tester, () => settingsProvider.isSyncedWithBackend);

      expect(find.text('Owner-Isolated Privacy'), findsOneWidget);
      expect(find.textContaining('Circadian Pulse'), findsNothing);
      expect(find.textContaining('heart rate'), findsNothing);

      // Toggle Private Listening Session -> PATCH
      await tester.tap(find.byKey(const Key('privacy_switch_private_session')));
      await pumpHttpUntil(
        tester,
        () =>
            !settingsProvider.isSyncing &&
            patchBodies.any((p) => p['privateSession'] == true),
      );
      expect(find.text('Private Session Active'), findsOneWidget);

      // AI Model Training Opt-In requires explicit consent dialog
      await tester.drag(find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('privacy_switch_ai_training')));
      await tester.pumpAndSettle();
      expect(find.text('Opt in to AI Model Improvement?'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('privacy_confirm_ai_training_button')),
      );
      await pumpHttpUntil(
        tester,
        () =>
            !settingsProvider.isSyncing &&
            patchBodies.any((p) => p['aiModelTrainingOptIn'] == true),
      );
      expect(settingsProvider.settings.aiModelTrainingOptIn, isTrue);

      // Clear Listening History confirmation -> DELETE /api/v1/users/me/privacy/listening-history
      await tester.drag(find.byType(ListView), const Offset(0, -240));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('privacy_tile_clear_listening_history')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('privacy_confirm_clear_history_button')),
      );
      await pumpHttpUntil(
        tester,
        () => !settingsProvider.isSyncing && clearedHistoryCalls == 1,
      );
      expect(clearedHistoryCalls, 1);

      // Clear Recent Searches confirmation -> DELETE /api/v1/users/me/privacy/search-history
      await tester.tap(
        find.byKey(const Key('privacy_tile_clear_search_history')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('privacy_confirm_clear_searches_button')),
      );
      await pumpHttpUntil(
        tester,
        () => !settingsProvider.isSyncing && clearedSearchCalls == 1,
      );
      expect(clearedSearchCalls, 1);

      // Navigate to Security Settings & verify SRS §12.2 disclosure
      await tester.drag(find.byType(ListView), const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(find.text('How Cadence AI Processes Data'), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('privacy_tile_open_security')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('privacy_tile_open_security')));
      await tester.pumpAndSettle();
      expect(pushedRoutes, contains(RouteNames.securitySettings));

      httpClient.close(force: true);
    },
  );

  testWidgets(
    'SecuritySettingsScreen loads real sessions, revokes others, exports JSON, and deletes account',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      var otherSessionRevoked = false;
      var accountDeleted = false;
      var passwordChanged = false;
      final now = DateTime.now().toUtc();

      late HttpServer server;
      await tester.runAsync(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest request) async {
          final raw = await utf8.decoder.bind(request).join();
          if (request.uri.path == '/api/v1/users/me/security' &&
              request.method == 'GET') {
            final sessions = <Map<String, Object?>>[
              <String, Object?>{
                'sessionId': 'ses_curr',
                'isCurrent': true,
                'label': 'Current Session',
                'createdAt': now.toIso8601String(),
                'expiresAt': now.add(const Duration(days: 7)).toIso8601String(),
              },
              if (!otherSessionRevoked)
                <String, Object?>{
                  'sessionId': 'ses_other',
                  'isCurrent': false,
                  'label': 'Secondary Session',
                  'createdAt': now
                      .subtract(const Duration(hours: 3))
                      .toIso8601String(),
                  'expiresAt': now
                      .add(const Duration(days: 7))
                      .toIso8601String(),
                },
            ];
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'userId': 'usr_sec_1',
                    'email': 'nina@cadence.ai',
                    'isEmailVerified': true,
                    'accountStatus': 'active',
                    'passwordHashAlgorithm': 'Argon2id',
                    'activeSessionsCount': sessions.length,
                    'sessions': sessions,
                  },
                }),
              );
            await request.response.close();
          } else if (request.uri.path ==
                  '/api/v1/users/me/security/change-password' &&
              request.method == 'POST') {
            passwordChanged = true;
            otherSessionRevoked = true;
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{'passwordUpdated': true},
                }),
              );
            await request.response.close();
          } else if (request.uri.path == '/api/v1/users/me/security/export' &&
              request.method == 'GET') {
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'exportedAt': now.toIso8601String(),
                    'user': <String, Object?>{'email': 'nina@cadence.ai'},
                  },
                }),
              );
            await request.response.close();
          } else if (request.uri.path == '/api/v1/users/me/security/account' &&
              request.method == 'DELETE') {
            final body = jsonDecode(raw) as Map<String, dynamic>;
            if (body['confirmation'] == 'DELETE' &&
                body['currentPassword'] == 'NewSecret99!') {
              accountDeleted = true;
              request.response
                ..statusCode = 200
                ..headers.contentType = ContentType.json
                ..write(
                  jsonEncode(<String, Object?>{
                    'success': true,
                    'data': <String, Object?>{'deleted': true},
                  }),
                );
            } else {
              request.response.statusCode = 401;
            }
            await request.response.close();
          } else {
            request.response.statusCode = 404;
            await request.response.close();
          }
        });
      });

      final httpClient = HttpClient();
      final baseUrl = 'http://${server.address.host}:${server.port}';
      final securityProvider = SecurityProvider(
        repository: SecurityRepository(
          service: SecurityService(
            apiClient: ApiClient(baseUrl: baseUrl, httpClient: httpClient),
          ),
        ),
        readAccessToken: () async => 'jwt_sec_1',
      );
      final authRepo = _TestAuthRepository(
        initialUser: const UserModel(
          id: 'usr_sec_1',
          email: 'nina@cadence.ai',
          displayName: 'Nina',
        ),
        token: 'jwt_sec_1',
      );
      final authProvider = AuthProvider(repository: authRepo);
      final pushedRoutes = <String>[];

      addTearDown(() async {
        httpClient.close(force: true);
        await server.close(force: true);
        securityProvider.dispose();
        authProvider.dispose();
        await authRepo.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: SecuritySettingsScreen(
            securityProvider: securityProvider,
            authProvider: authProvider,
          ),
          onGenerateRoute: (settings) {
            pushedRoutes.add(settings.name ?? '');
            return MaterialPageRoute<void>(
              builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
            );
          },
        ),
      );

      await pumpHttpUntil(tester, () => securityProvider.overview != null);

      // Verify real security data & zero fabricated Stitch items
      expect(find.text('nina@cadence.ai'), findsOneWidget);
      expect(find.text('Current Session'), findsOneWidget);
      expect(find.text('Secondary Session'), findsOneWidget);
      expect(find.textContaining('Google Pixel'), findsNothing);
      expect(find.textContaining('Chord Mojo'), findsNothing);
      expect(find.textContaining('Excellent 98%'), findsNothing);

      // Change Password dialog -> updates password & revokes Secondary Session
      await tester.tap(find.byKey(const Key('security_tile_change_password')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('security_current_password_input')),
        'OldSecret12!',
      );
      await tester.enterText(
        find.byKey(const Key('security_new_password_input')),
        'NewSecret99!',
      );
      await tester.enterText(
        find.byKey(const Key('security_confirm_password_input')),
        'NewSecret99!',
      );
      await tester.tap(
        find.byKey(const Key('security_submit_password_button')),
      );
      await pumpHttpUntil(
        tester,
        () => passwordChanged && !securityProvider.isMutating,
      );
      await tester.pumpAndSettle();
      expect(find.text('Secondary Session'), findsNothing);

      // Export Account Data -> shows sanitized JSON preview
      await tester.scrollUntilVisible(
        find.byKey(const Key('security_tile_export_data')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('security_tile_export_data')));
      await pumpHttpUntil(
        tester,
        () => securityProvider.lastExportJson != null,
      );
      await tester.pumpAndSettle();
      expect(find.text('Account Data Export (JSON)'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      // Delete Account confirmation flow
      await tester.scrollUntilVisible(
        find.byKey(const Key('security_tile_delete_account')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('security_tile_delete_account')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('security_delete_password_input')),
        'NewSecret99!',
      );
      await tester.enterText(
        find.byKey(const Key('security_delete_confirm_input')),
        'DELETE',
      );
      await tester.tap(
        find.byKey(const Key('security_confirm_delete_account_button')),
      );
      await pumpHttpUntil(
        tester,
        () => accountDeleted && authRepo.signedOutCalled,
      );
      await tester.pumpAndSettle();

      expect(accountDeleted, isTrue);
      expect(authRepo.signedOutCalled, isTrue);
      expect(pushedRoutes, contains(RouteNames.welcome));

      httpClient.close(force: true);
    },
  );
}
