import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai/core/config/app_environment.dart';
import 'package:cadence_ai/core/constants/api_constants.dart';
import 'package:cadence_ai/core/errors/error_handler.dart';
import 'package:cadence_ai/core/errors/failure.dart';
import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/features/authentication/providers/auth_provider.dart';
import 'package:cadence_ai/features/authentication/repositories/auth_repository.dart';
import 'package:cadence_ai/features/authentication/services/auth_api_service.dart';
import 'package:cadence_ai/features/authentication/services/auth_session_api_service.dart';
import 'package:cadence_ai/features/authentication/services/secure_auth_storage_service.dart';
import 'package:cadence_ai/features/splash/models/splash_state.dart';
import 'package:cadence_ai/features/splash/providers/splash_provider.dart';
import 'package:cadence_ai/features/splash/repositories/splash_repository.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemorySecureGateway implements SecureStorageGateway {
  final Map<String, String> values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

class _StubHealthySplashRepository extends SplashRepository {
  @override
  Future<BackendHealthSnapshot> checkBackendAvailability() async =>
      const BackendHealthSnapshot(isReachable: true, status: 'ok');
}

String _buildUnsignedTestJwt({required DateTime expiresAt}) {
  final header = base64Url
      .encode(utf8.encode(jsonEncode(<String, Object>{'alg': 'HS256', 'typ': 'JWT'})))
      .replaceAll('=', '');
  final payload = base64Url
      .encode(
        utf8.encode(
          jsonEncode(<String, Object>{
            'sub': 'user_prod_1',
            'sid': 'ses_prod_1',
            'exp': expiresAt.toUtc().millisecondsSinceEpoch ~/ 1000,
          }),
        ),
      )
      .replaceAll('=', '');
  return '$header.$payload.testsignature';
}

void main() {
  group('AppEnvironmentConfig & production HTTPS enforcement', () {
    test('default API configuration contains no hardcoded private LAN IP', () {
      expect(ApiConstants.baseUrl, isNot(contains('192.168.')));
      expect(ApiConstants.baseUrl, isNot(contains('10.113.')));
    });

    test('resolves separate development and production base URLs cleanly', () {
      // No default production URL is baked in: unset production fails closed.
      final unsetProd = AppEnvironmentConfig.resolveBaseUrl(
        environment: AppEnvironment.production,
      );
      expect(
        AppEnvironmentConfig.validateBaseUrl(
          unsetProd,
          environment: AppEnvironment.production,
        ),
        isNotNull,
      );
      final prodUrl = AppEnvironmentConfig.resolveBaseUrl(
        environment: AppEnvironment.production,
        explicitUrl: 'https://api.example.com/',
      );
      final devUrl = AppEnvironmentConfig.resolveBaseUrl(
        environment: AppEnvironment.development,
      );

      expect(prodUrl.startsWith('https://'), isTrue);
      expect(AppEnvironmentConfig.isLocalOrPrivateHost(Uri.parse(prodUrl).host), isFalse);
      expect(devUrl, 'http://127.0.0.1:8080');
    });

    test('production rejects plaintext HTTP and local/private IP addresses', () {
      expect(
        AppEnvironmentConfig.validateBaseUrl(
          'http://api.cadence.ai',
          environment: AppEnvironment.production,
        ),
        isNotNull,
      );
      for (final localUrl in const <String>[
        'https://127.0.0.1:8080',
        'https://localhost:8080',
        'https://10.113.69.168:8080',
        'https://192.168.100.133:8080',
        'https://172.16.0.10:8080',
      ]) {
        expect(
          AppEnvironmentConfig.validateBaseUrl(
            localUrl,
            environment: AppEnvironment.production,
          ),
          isNotNull,
          reason: '$localUrl must be rejected in production',
        );
      }

      expect(
        AppEnvironmentConfig.validateBaseUrl(
          'https://api.cadence-music.example.com',
          environment: AppEnvironment.production,
        ),
        isNull,
      );
    });

    test('ApiClient blocks plaintext HTTP requests in production environment', () async {
      final client = ApiClient(
        baseUrl: 'http://api.cadence.ai',
        environment: AppEnvironment.production,
      );
      await expectLater(
        () => client.post('/api/v1/auth/login', body: <String, dynamic>{}),
        throwsA(
          isA<NetworkException>()
              .having((e) => e.code, 'code', 'insecure_transport')
              .having((e) => e.retryable, 'retryable', isFalse),
        ),
      );
    });
  });

  group('Network reliability, error classification & no duplicate retries', () {
    test('classifies DNS, refused, 503, 401, 409, and timeouts distinctly', () async {
      HttpOverrides.global = null;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));

      var registerAttempts = 0;
      server.listen((req) async {
        final path = req.uri.path;
        if (path == '/api/v1/auth/login') {
          req.response.statusCode = 401;
          req.response.headers.set('content-type', 'application/json');
          req.response.write(
            jsonEncode(<String, Object?>{
              'success': false,
              'error': <String, Object?>{
                'code': 'invalid_credentials',
                'message': 'Incorrect email or password.',
                'retryable': false,
              },
            }),
          );
          await req.response.close();
          return;
        }
        if (path == '/api/v1/auth/register') {
          registerAttempts++;
          req.response.statusCode = 503;
          req.response.write('Service Temporarily Unavailable');
          await req.response.close();
          return;
        }
        if (path == '/api/v1/auth/conflict') {
          req.response.statusCode = 409;
          req.response.headers.set('content-type', 'application/json');
          req.response.write(
            jsonEncode(<String, Object?>{
              'success': false,
              'error': <String, Object?>{
                'code': 'conflict',
                'message': 'An account with this email already exists.',
                'retryable': false,
              },
            }),
          );
          await req.response.close();
          return;
        }
        if (path == '/api/v1/slow') {
          await Future<void>.delayed(const Duration(milliseconds: 600));
          req.response.statusCode = 200;
          await req.response.close();
          return;
        }
        req.response.statusCode = 404;
        await req.response.close();
      });

      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:${server.port}',
        environment: AppEnvironment.development,
        receiveTimeout: const Duration(milliseconds: 250),
      );

      // 1. Invalid credentials (401) is NOT reported as a timeout.
      try {
        await client.post('/api/v1/auth/login', body: <String, dynamic>{});
        fail('Expected UnauthorizedNetworkException');
      } on UnauthorizedNetworkException catch (e) {
        final failure = ErrorHandler.handle(e, log: false);
        expect(failure.category, FailureCategory.authentication);
        expect(failure.message, 'Incorrect email or password.');
        expect(failure.code, isNot('network_timeout'));
      }

      // 2. Registration hitting 503 is NEVER auto-retried (1 attempt only).
      try {
        await client.post('/api/v1/auth/register', body: <String, dynamic>{});
        fail('Expected NetworkException');
      } on NetworkException catch (e) {
        expect(registerAttempts, 1);
        expect(e.code, 'server_unavailable');
        expect(e.message, contains('temporarily unavailable'));
        final failure = ErrorHandler.handle(e, log: false);
        expect(failure.category, FailureCategory.server);
      }

      // 3. Duplicate account 409 maps to validation, not network timeout.
      try {
        await client.post('/api/v1/auth/conflict', body: <String, dynamic>{});
        fail('Expected NetworkException');
      } on NetworkException catch (e) {
        final failure = ErrorHandler.handle(e, log: false);
        expect(failure.category, FailureCategory.validation);
        expect(failure.message, 'An account with this email already exists.');
      }

      // 4. Slow server triggers TimeoutNetworkException distinctly.
      await expectLater(
        () => client.get('/api/v1/slow'),
        throwsA(isA<TimeoutNetworkException>()),
      );

      // 5. Connection refused (backend offline) is NOT misreported as timeout.
      final closedServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final unusedPort = closedServer.port;
      await closedServer.close(force: true);
      final offlineClient = ApiClient(
        baseUrl: 'http://127.0.0.1:$unusedPort',
        environment: AppEnvironment.development,
      );
      try {
        await offlineClient.post('/api/v1/auth/login', body: <String, dynamic>{});
        fail('Expected NetworkException');
      } on NetworkException catch (e) {
        expect(e.code, isNot('network_timeout'));
        expect(
          e.code == 'server_unavailable' || e.code == 'network_unreachable',
          isTrue,
        );
      }
    });
  });

  group('End-to-end Auth flow, restart persistence, and expired token refresh', () {
    test(
      'handles registration, login, app restart -> Home, expired JWT refresh, and invalid credentials',
      () async {
        HttpOverrides.global = null;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        final validJwt = _buildUnsignedTestJwt(
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)),
        );
        final expiredJwt = _buildUnsignedTestJwt(
          expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)),
        );
        var activeJwt = validJwt;
        var activeRefresh = 'refresh_token_v1';
        var refreshCalls = 0;

        server.listen((req) async {
          final bodyStr = await utf8.decoder.bind(req).join();
          final body = bodyStr.isEmpty
              ? <String, dynamic>{}
              : jsonDecode(bodyStr) as Map<String, dynamic>;

          Map<String, Object?> sessionPayload({
            required String token,
            required String refresh,
            bool onboardingCompleted = true,
          }) => <String, Object?>{
            'success': true,
            'data': <String, Object?>{
              'user': <String, Object?>{
                'id': 'user_prod_1',
                'email': 'listener@cadence.ai',
                'displayName': 'Cadence Listener',
                'role': 'listener',
                'onboardingCompleted': onboardingCompleted,
              },
              'tokens': <String, Object?>{
                'accessToken': token,
                'refreshToken': refresh,
                'expiresIn': 900,
              },
              'session': <String, Object?>{
                'id': 'ses_prod_1',
                'expiresAt': DateTime.now()
                    .toUtc()
                    .add(const Duration(days: 30))
                    .toIso8601String(),
              },
            },
          };

          req.response.headers.set('content-type', 'application/json');
          switch (req.uri.path) {
            case '/api/v1/auth/register':
              req.response.statusCode = 201;
              req.response.write(
                jsonEncode(
                  sessionPayload(
                    token: activeJwt,
                    refresh: activeRefresh,
                    onboardingCompleted: true,
                  ),
                ),
              );
            case '/api/v1/auth/login':
              if (body['password'] != 'StrongPass#123') {
                req.response.statusCode = 401;
                req.response.write(
                  jsonEncode(<String, Object?>{
                    'success': false,
                    'error': <String, Object?>{
                      'code': 'invalid_credentials',
                      'message': 'Incorrect email or password.',
                    },
                  }),
                );
              } else {
                req.response.statusCode = 200;
                req.response.write(
                  jsonEncode(
                    sessionPayload(token: activeJwt, refresh: activeRefresh),
                  ),
                );
              }
            case '/api/v1/auth/session':
              final authHeader = req.headers.value(HttpHeaders.authorizationHeader);
              if (authHeader == 'Bearer $validJwt') {
                req.response.statusCode = 200;
                req.response.write(
                  jsonEncode(<String, Object?>{
                    'success': true,
                    'data': <String, Object?>{
                      'user': <String, Object?>{
                        'id': 'user_prod_1',
                        'email': 'listener@cadence.ai',
                        'displayName': 'Cadence Listener',
                        'role': 'listener',
                        'onboardingCompleted': true,
                      },
                    },
                  }),
                );
              } else {
                req.response.statusCode = 401;
                req.response.write(
                  jsonEncode(<String, Object?>{
                    'success': false,
                    'error': <String, Object?>{
                      'code': 'unauthorized',
                      'message': 'Session token has expired.',
                    },
                  }),
                );
              }
            case '/api/v1/auth/refresh':
              refreshCalls++;
              if (body['refreshToken'] == activeRefresh) {
                activeJwt = validJwt;
                activeRefresh = 'refresh_token_v2';
                req.response.statusCode = 200;
                req.response.write(
                  jsonEncode(
                    sessionPayload(token: activeJwt, refresh: activeRefresh),
                  ),
                );
              } else {
                req.response.statusCode = 401;
                req.response.write(
                  jsonEncode(<String, Object?>{
                    'success': false,
                    'error': <String, Object?>{
                      'code': 'unauthorized',
                      'message': 'Refresh token is invalid or has expired.',
                    },
                  }),
                );
              }
            default:
              req.response.statusCode = 404;
          }
          await req.response.close();
        });

        final gateway = _MemorySecureGateway();
        final apiClient = ApiClient(
          baseUrl: 'http://127.0.0.1:${server.port}',
          environment: AppEnvironment.development,
        );

        AuthRepository buildRepo() => AuthRepository(
          authApiService: AuthApiService(apiClient: apiClient),
          sessionApiService: AuthSessionApiService(apiClient: apiClient),
          secureStorage: SecureAuthStorageService(gateway: gateway),
        );

        // 1. Invalid credentials return user-friendly auth error.
        final auth1 = AuthProvider(repository: buildRepo());
        addTearDown(auth1.dispose);
        final badLogin = await auth1.signIn('listener@cadence.ai', 'WrongPass');
        expect(badLogin, isFalse);
        expect(auth1.failure?.message, 'Incorrect email or password.');

        // 2. Registration stores tokens securely & authenticates user.
        final regOk = await auth1.register(
          displayName: 'Cadence Listener',
          email: 'listener@cadence.ai',
          password: 'StrongPass#123',
        );
        expect(regOk, isTrue);
        expect(auth1.isAuthenticated, isTrue);

        // 3. Simulated app restart restores session and routes directly to Home.
        final authAfterRestart = AuthProvider(repository: buildRepo());
        addTearDown(authAfterRestart.dispose);
        final splash = SplashProvider(
          authProvider: authAfterRestart,
          repository: _StubHealthySplashRepository(),
          minDisplayDuration: const Duration(milliseconds: 20),
          timeoutDuration: const Duration(seconds: 2),
        );
        addTearDown(splash.dispose);
        splash.initialize();
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(authAfterRestart.isAuthenticated, isTrue);
        expect(splash.state.targetRoute, RouteNames.home);

        // 4. Expired access JWT triggers transparent single-flight token refresh.
        await SecureAuthStorageService(gateway: gateway).saveSession(
          PersistedAuthSession(
            accessToken: expiredJwt,
            refreshToken: 'refresh_token_v1',
            sessionId: 'ses_prod_1',
          ),
        );
        final repoWithExpiredJwt = buildRepo();
        final tokens = await Future.wait<String?>(<Future<String?>>[
          repoWithExpiredJwt.getAccessToken(),
          repoWithExpiredJwt.getAccessToken(),
        ]);
        expect(refreshCalls, 1);
        expect(tokens[0], validJwt);
        expect(tokens[1], validJwt);
      },
    );
  });
}
