import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryUserPreferencesRepository implements UserPreferencesRepository {
  _InMemoryUserPreferencesRepository(this._store);

  final Map<String, UserPreferencesModel> _store;

  @override
  Future<UserPreferencesModel?> findPreferencesByUserId(String userId) async {
    return _store[userId];
  }

  @override
  Future<UserPreferencesModel?> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  }) async {
    final existing = _store[userId];
    if (existing == null) return null;

    final updated = UserPreferencesModel(
      userId: existing.userId,
      favoriteGenres: update.favoriteGenres ?? existing.favoriteGenres,
      preferredLanguage: update.preferredLanguage ?? existing.preferredLanguage,
      darkMode: update.darkMode ?? existing.darkMode,
      onboardingCompleted:
          update.onboardingCompleted ?? existing.onboardingCompleted,
      updatedAt: DateTime.now().toUtc(),
    );
    _store[userId] = updated;
    return updated;
  }
}

class _StubSessionRepository implements SessionRepository {
  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async => null;

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => null;
}

void main() {
  const testSecret = 'test-signing-secret-users-preferences-only';
  late Handler handler;
  late _InMemoryUserPreferencesRepository prefsRepo;

  String signToken(String userId) {
    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': 'ses_01',
      'role': 'listener',
    });
    return jwt.sign(
      SecretKey(testSecret),
      expiresIn: const Duration(minutes: 15),
    );
  }

  setUp(() {
    final env = EnvironmentConfig.fromMap(const <String, String>{
      'APP_ENV': 'test',
      'JWT_SECRET': testSecret,
    });
    final config = AppConfig.fromEnvironment(env);

    prefsRepo = _InMemoryUserPreferencesRepository(
      <String, UserPreferencesModel>{
        'usr_01': const UserPreferencesModel(
          userId: 'usr_01',
          favoriteGenres: <String>['Lo-Fi'],
          preferredLanguage: 'en',
          darkMode: true,
          onboardingCompleted: false,
        ),
      },
    );

    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: _StubSessionRepository(),
    );
    final userRoutes = UserRoutes(
      authSessionService: authSessionService,
      preferencesController: UserPreferencesController(
        UserPreferencesService(prefsRepo),
      ),
    );
    final registry = RouteRegistry(
      healthRoutes: HealthRoutes(HealthController(config: config)),
      usersRouter: userRoutes.router,
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: registry,
      logSink: (_) {},
    ).buildHandler();
  });

  group('/api/v1/users/me/preferences', () {
    test('GET returns 200 with authenticated user preferences', () async {
      final token = signToken('usr_01');
      final request = Request(
        'GET',
        Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
        headers: <String, String>{'authorization': 'Bearer $token'},
      );

      final response = await handler(request);
      expect(response.statusCode, 200);

      final body =
          jsonDecode(await response.readAsString()) as Map<String, Object?>;
      expect(body['success'], isTrue);
      final data = body['data'] as Map<String, Object?>;
      expect(data['userId'], 'usr_01');
      expect(data['onboardingCompleted'], isFalse);
      expect(data['favoriteGenres'], <String>['Lo-Fi']);
    });

    test('PATCH persists genres, language, and onboardingCompleted for canonical user', () async {
      final token = signToken('usr_01');
      final request = Request(
        'PATCH',
        Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
        headers: <String, String>{
          'authorization': 'Bearer $token',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, Object?>{
          'userId': 'spoofed_other_user',
          'favoriteGenres': <String>['Synthwave', 'Lo-Fi', 'lo-fi'],
          'preferredLanguage': 'ur',
          'onboardingCompleted': true,
        }),
      );

      final response = await handler(request);
      expect(response.statusCode, 200);

      final body =
          jsonDecode(await response.readAsString()) as Map<String, Object?>;
      final data = body['data'] as Map<String, Object?>;
      expect(data['userId'], 'usr_01');
      expect(data['favoriteGenres'], <String>['Synthwave', 'Lo-Fi']);
      expect(data['preferredLanguage'], 'ur');
      expect(data['onboardingCompleted'], isTrue);
    });

    test('PATCH rejects unsupported language with 400', () async {
      final token = signToken('usr_01');
      final request = Request(
        'PATCH',
        Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
        headers: <String, String>{
          'authorization': 'Bearer $token',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, Object?>{'preferredLanguage': 'xx'}),
      );

      final response = await handler(request);
      expect(response.statusCode, 400);
    });

    test('PATCH rejects unauthenticated request with 401', () async {
      final request = Request(
        'PATCH',
        Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
        body: jsonEncode(<String, Object?>{'onboardingCompleted': true}),
      );

      final response = await handler(request);
      expect(response.statusCode, 401);
    });

    test(
      'PATCH returns 404 when authenticated user record is missing',
      () async {
        final token = signToken('usr_missing');
        final request = Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'onboardingCompleted': true}),
        );

        final response = await handler(request);
        expect(response.statusCode, 404);
      },
    );
  });
}
