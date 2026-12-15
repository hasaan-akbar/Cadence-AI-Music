import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/authentication/models/user_model.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/profile/providers/profile_provider.dart';
import 'package:cadence_ai/features/profile/repositories/profile_repository.dart';
import 'package:cadence_ai/features/profile/screens/edit_profile_screen.dart';
import 'package:cadence_ai/features/profile/services/profile_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Valid 1x1 transparent PNG bytes for Image.memory preview & GridFS upload.
final Uint8List _samplePngBytes = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  ),
);

class _TestAuthRepository extends AuthRepository {
  _TestAuthRepository({this.initialUser, this.token});

  final UserModel? initialUser;
  final String? token;
  final StreamController<UserModel?> _controller =
      StreamController<UserModel?>.broadcast();

  @override
  Stream<UserModel?> get authStateChanges async* {
    yield initialUser;
    yield* _controller.stream;
  }

  @override
  Future<String?> getAccessToken() async => token;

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

  testWidgets('unauthenticated user sees Sign In gate and cannot edit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final profileProvider = ProfileProvider(readAccessToken: () async => null);
    addTearDown(profileProvider.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: EditProfileScreen(profileProvider: profileProvider),
        onGenerateRoute: (settings) => MaterialPageRoute<void>(
          builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in to edit profile'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
  });

  testWidgets(
    'validates fields, uploads avatar to GridFS, saves PATCH /api/v1/users/me, and syncs providers',
    (tester) async {
      HttpOverrides.global = null;
      tester.view.physicalSize = const Size(430, 932);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      Map<String, dynamic>? capturedUploadBody;
      Map<String, dynamic>? capturedPatchBody;
      String? capturedUploadAuth;
      String? capturedPatchAuth;

      late HttpServer server;
      await tester.runAsync(() async {
        server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        server.listen((HttpRequest request) async {
          final rawBody = await utf8.decoder.bind(request).join();
          if (request.uri.path == '/api/v1/users/me' &&
              request.method == 'GET') {
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'userId': 'usr_50',
                    'email': 'aria@cadence.ai',
                    'displayName': 'Aria Patel',
                    'handle': 'aria.patel',
                    'bio': 'Initial bio',
                    'isEmailVerified': true,
                    'planLabel': 'Free Listener',
                    'favoriteGenres': <String>['Ambient'],
                    'stats': <String, Object?>{},
                  },
                }),
              );
            await request.response.close();
          } else if (request.uri.path == '/api/v1/media/upload' &&
              request.method == 'POST') {
            capturedUploadAuth = request.headers.value('authorization');
            capturedUploadBody = jsonDecode(rawBody) as Map<String, dynamic>;
            request.response
              ..statusCode = 201
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'mediaId': 'med_gridfs_avatar_99',
                    'url': '/api/v1/media/med_gridfs_avatar_99/stream',
                    'fileName': capturedUploadBody!['fileName'],
                    'mimeType': capturedUploadBody!['mimeType'],
                    'purpose': 'profile_avatar',
                  },
                }),
              );
            await request.response.close();
          } else if (request.uri.path == '/api/v1/users/me' &&
              request.method == 'PATCH') {
            capturedPatchAuth = request.headers.value('authorization');
            capturedPatchBody = jsonDecode(rawBody) as Map<String, dynamic>;
            request.response
              ..statusCode = 200
              ..headers.contentType = ContentType.json
              ..write(
                jsonEncode(<String, Object?>{
                  'success': true,
                  'data': <String, Object?>{
                    'userId': 'usr_50',
                    'email': 'aria@cadence.ai',
                    'displayName':
                        capturedPatchBody!['displayName'] ?? 'Aria Patel',
                    'handle': capturedPatchBody!['handle'] ?? 'aria.patel',
                    'bio': capturedPatchBody!['bio'],
                    'avatarUrl': '/api/v1/media/med_gridfs_avatar_99/stream',
                    'isEmailVerified': true,
                    'planLabel': 'Free Listener',
                    'favoriteGenres':
                        capturedPatchBody!['favoriteGenres'] ??
                        <String>['Ambient'],
                    'stats': <String, Object?>{},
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
        readAccessToken: () async => 'jwt_edit_50',
      );
      final authRepo = _TestAuthRepository(
        initialUser: const UserModel(
          id: 'usr_50',
          email: 'aria@cadence.ai',
          displayName: 'Aria Patel',
        ),
        token: 'jwt_edit_50',
      );
      final authProvider = AuthProvider(repository: authRepo);

      addTearDown(() async {
        httpClient.close(force: true);
        await server.close(force: true);
        profileProvider.dispose();
        authProvider.dispose();
        await authRepo.dispose();
      });

      bool? popResult;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    popResult = await Navigator.of(context).push<bool>(
                      MaterialPageRoute<bool>(
                        builder: (_) => EditProfileScreen(
                          profileProvider: profileProvider,
                          authProvider: authProvider,
                          onPickAvatarImage: () async => SelectedAvatarMedia(
                            fileName: 'aria_new.png',
                            mimeType: 'image/png',
                            bytes: _samplePngBytes,
                          ),
                        ),
                      ),
                    );
                  },
                  child: const Text('OPEN EDIT'),
                ),
              ),
            ),
          ),
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            builder: (_) => Scaffold(body: Text('ROUTE ${settings.name}')),
          ),
        ),
      );

      await tester.tap(find.text('OPEN EDIT'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      await pumpHttpUntil(tester, () => profileProvider.profile != null);

      // Verify pre-populated values
      expect(find.text('Aria Patel'), findsOneWidget);
      expect(find.text('aria@cadence.ai'), findsOneWidget);

      // Validation check: short display name should show error & not call PATCH
      await tester.enterText(
        find.byKey(const Key('edit_profile_display_name_input')),
        'A',
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('edit_profile_save_button')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('edit_profile_save_button')));
      await tester.pump();
      expect(
        find.text('Display name must be at least 2 characters.'),
        findsOneWidget,
      );
      expect(capturedPatchBody, isNull);

      // Enter valid updated details
      await tester.scrollUntilVisible(
        find.byKey(const Key('edit_profile_change_photo_button')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(
        find.byKey(const Key('edit_profile_change_photo_button')),
      );
      await tester.pump();
      expect(
        find.textContaining('Queued for GridFS upload: aria_new.png'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('edit_profile_display_name_input')),
        'Aria Soundwave',
      );
      await tester.enterText(
        find.byKey(const Key('edit_profile_handle_input')),
        'aria.soundwave',
      );
      await tester.enterText(
        find.byKey(const Key('edit_profile_bio_input')),
        'Synth designer & vinyl archivist',
      );

      // Select an additional favorite genre
      await tester.scrollUntilVisible(
        find.widgetWithText(FilterChip, 'Synthwave'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.widgetWithText(FilterChip, 'Synthwave'));
      await tester.pump();

      // Save changes
      await tester.scrollUntilVisible(
        find.byKey(const Key('edit_profile_save_button')),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('edit_profile_save_button')));

      await pumpHttpUntil(tester, () => popResult == true);
      await tester.pumpAndSettle();

      // Verify GridFS upload request
      expect(capturedUploadAuth, 'Bearer jwt_edit_50');
      expect(capturedUploadBody?['purpose'], 'profile_avatar');
      expect(capturedUploadBody?['mimeType'], 'image/png');
      expect(capturedUploadBody?['fileName'], 'aria_new.png');

      // Verify PATCH /api/v1/users/me request
      expect(capturedPatchAuth, 'Bearer jwt_edit_50');
      expect(capturedPatchBody?['displayName'], 'Aria Soundwave');
      expect(capturedPatchBody?['handle'], 'aria.soundwave');
      expect(capturedPatchBody?['bio'], 'Synth designer & vinyl archivist');
      expect(capturedPatchBody?['avatarMediaId'], 'med_gridfs_avatar_99');
      expect(
        capturedPatchBody?['favoriteGenres'],
        containsAll(<String>['Ambient', 'Synthwave']),
      );

      // Verify synchronized state across ProfileProvider and AuthProvider
      expect(profileProvider.profile?.displayName, 'Aria Soundwave');
      expect(
        profileProvider.profile?.avatarUrl,
        '/api/v1/media/med_gridfs_avatar_99/stream',
      );
      expect(authProvider.user?.displayName, 'Aria Soundwave');
      expect(
        authProvider.user?.avatarUrl,
        '/api/v1/media/med_gridfs_avatar_99/stream',
      );

      // Verify popped back to caller
      expect(find.text('OPEN EDIT'), findsOneWidget);

      httpClient.close(force: true);
    },
  );
}
