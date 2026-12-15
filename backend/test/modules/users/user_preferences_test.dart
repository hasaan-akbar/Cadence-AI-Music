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

    final existingAudio = existing.audio;
    final audioUpdate = update.audio;
    final updatedAudio = audioUpdate == null
        ? existingAudio
        : AudioPreferencesModel(
            streamingQuality:
                audioUpdate.streamingQuality ?? existingAudio.streamingQuality,
            wifiStreamingQuality:
                audioUpdate.wifiStreamingQuality ??
                existingAudio.wifiStreamingQuality,
            downloadQuality:
                audioUpdate.downloadQuality ?? existingAudio.downloadQuality,
            crossfadeSeconds:
                audioUpdate.crossfadeSeconds ?? existingAudio.crossfadeSeconds,
            gaplessPlayback:
                audioUpdate.gaplessPlayback ?? existingAudio.gaplessPlayback,
            normalizeVolume:
                audioUpdate.normalizeVolume ?? existingAudio.normalizeVolume,
            monoAudio: audioUpdate.monoAudio ?? existingAudio.monoAudio,
            channelBalance:
                audioUpdate.channelBalance ?? existingAudio.channelBalance,
            bufferProfile:
                audioUpdate.bufferProfile ?? existingAudio.bufferProfile,
            equalizerEnabled:
                audioUpdate.equalizerEnabled ?? existingAudio.equalizerEnabled,
            equalizerPreset:
                audioUpdate.equalizerPreset ?? existingAudio.equalizerPreset,
            equalizerPreampDb:
                audioUpdate.equalizerPreampDb ??
                existingAudio.equalizerPreampDb,
            equalizerBands:
                audioUpdate.equalizerBands ?? existingAudio.equalizerBands,
          );

    final updated = UserPreferencesModel(
      userId: existing.userId,
      favoriteGenres: update.favoriteGenres ?? existing.favoriteGenres,
      preferredLanguage: update.preferredLanguage ?? existing.preferredLanguage,
      darkMode: update.darkMode ?? existing.darkMode,
      onboardingCompleted:
          update.onboardingCompleted ?? existing.onboardingCompleted,
      pushNotificationsEnabled:
          update.pushNotificationsEnabled ?? existing.pushNotificationsEnabled,
      dataSaverMode: update.dataSaverMode ?? existing.dataSaverMode,
      wifiOnlyDownloads: update.wifiOnlyDownloads ?? existing.wifiOnlyDownloads,
      aiCopilotEnabled: update.aiCopilotEnabled ?? existing.aiCopilotEnabled,
      privateSession: update.privateSession ?? existing.privateSession,
      personalizationEnabled:
          update.personalizationEnabled ?? existing.personalizationEnabled,
      saveListeningHistory:
          update.saveListeningHistory ?? existing.saveListeningHistory,
      analyticsEnabled: update.analyticsEnabled ?? existing.analyticsEnabled,
      aiModelTrainingOptIn:
          update.aiModelTrainingOptIn ?? existing.aiModelTrainingOptIn,
      audio: updatedAudio,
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
      final audio = data['audio'] as Map<String, Object?>;
      expect(audio['streamingQuality'], 'high');
      expect(audio['wifiStreamingQuality'], 'lossless');
      expect(audio['normalizeVolume'], isTrue);
      expect(audio['gaplessPlayback'], isTrue);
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

    test('PATCH persists partial audio settings inside canonical user preferences without clobbering other preferences', () async {
      final token = signToken('usr_01');
      final request = Request(
        'PATCH',
        Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
        headers: <String, String>{
          'authorization': 'Bearer $token',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, Object?>{
          'audio': <String, Object?>{
            'streamingQuality': 'lossless',
            'wifiStreamingQuality': 'hires',
            'downloadQuality': 'high',
            'crossfadeSeconds': 4,
            'gaplessPlayback': false,
            'normalizeVolume': false,
            'monoAudio': true,
            'channelBalance': -0.25,
            'bufferProfile': 'low',
            'equalizerEnabled': true,
            'equalizerPreset': 'bass_boost',
            'equalizerPreampDb': 2.5,
            'equalizerBands': <double>[2.0, 1.0, 0.0, -1.5, 3.0],
          },
        }),
      );

      final response = await handler(request);
      expect(response.statusCode, 200);
      final body =
          jsonDecode(await response.readAsString()) as Map<String, Object?>;
      final data = body['data'] as Map<String, Object?>;
      // Existing preferences remain intact
      expect(data['favoriteGenres'], <String>['Lo-Fi']);
      final audio = data['audio'] as Map<String, Object?>;
      expect(audio['streamingQuality'], 'lossless');
      expect(audio['wifiStreamingQuality'], 'hires');
      expect(audio['downloadQuality'], 'high');
      expect(audio['crossfadeSeconds'], 4);
      expect(audio['gaplessPlayback'], isFalse);
      expect(audio['normalizeVolume'], isFalse);
      expect(audio['monoAudio'], isTrue);
      expect(audio['channelBalance'], -0.25);
      expect(audio['bufferProfile'], 'low');
      expect(audio['equalizerEnabled'], isTrue);
      expect(audio['equalizerPreset'], 'bass_boost');
      expect(audio['equalizerPreampDb'], 2.5);
      expect(audio['equalizerBands'], <double>[2.0, 1.0, 0.0, -1.5, 3.0]);
    });

    test('PATCH rejects invalid audio preference values with 400', () async {
      final token = signToken('usr_01');
      Future<Response> patchAudio(Map<String, Object?> audio) async {
        return handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{'audio': audio}),
          ),
        );
      }

      expect(
        (await patchAudio(<String, Object?>{'streamingQuality': 'dsd999'}))
            .statusCode,
        400,
      );
      expect(
        (await patchAudio(<String, Object?>{'crossfadeSeconds': 25}))
            .statusCode,
        400,
      );
      expect(
        (await patchAudio(<String, Object?>{'bufferProfile': 'zero_ms'}))
            .statusCode,
        400,
      );
      expect(
        (await patchAudio(<String, Object?>{'channelBalance': 2.5})).statusCode,
        400,
      );
      expect(
        (await patchAudio(<String, Object?>{
          'equalizerBands': <double>[0, 0],
        })).statusCode,
        400,
      );
      expect(
        (await patchAudio(<String, Object?>{'equalizerPreset': '432hz_magic'}))
            .statusCode,
        400,
      );
      expect(
        (await patchAudio(<String, Object?>{'equalizerPreampDb': 12.0}))
            .statusCode,
        400,
      );
    });

    test('PATCH persists app settings flags (dataSaverMode, wifiOnlyDownloads, pushNotificationsEnabled, aiCopilotEnabled) and pa language', () async {
      final token = signToken('usr_01');
      final response = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'preferredLanguage': 'pa',
            'dataSaverMode': true,
            'wifiOnlyDownloads': false,
            'pushNotificationsEnabled': false,
            'aiCopilotEnabled': false,
          }),
        ),
      );

      expect(response.statusCode, 200);
      final body =
          jsonDecode(await response.readAsString()) as Map<String, Object?>;
      final data = body['data'] as Map<String, Object?>;
      expect(data['preferredLanguage'], 'pa');
      expect(data['dataSaverMode'], isTrue);
      expect(data['wifiOnlyDownloads'], isFalse);
      expect(data['pushNotificationsEnabled'], isFalse);
      expect(data['aiCopilotEnabled'], isFalse);
    });

    test('PATCH rejects non-boolean app settings flags with 400', () async {
      final token = signToken('usr_01');
      final response = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'dataSaverMode': 'yes'}),
        ),
      );
      expect(response.statusCode, 400);
    });

    test('PATCH persists app settings flags (dataSaverMode, wifiOnlyDownloads, pushNotificationsEnabled, aiCopilotEnabled) and pa language', () async {
      final token = signToken('usr_01');
      final response = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'preferredLanguage': 'pa',
            'dataSaverMode': true,
            'wifiOnlyDownloads': false,
            'pushNotificationsEnabled': false,
            'aiCopilotEnabled': false,
          }),
        ),
      );

      expect(response.statusCode, 200);
      final body =
          jsonDecode(await response.readAsString()) as Map<String, Object?>;
      final data = body['data'] as Map<String, Object?>;
      expect(data['preferredLanguage'], 'pa');
      expect(data['dataSaverMode'], isTrue);
      expect(data['wifiOnlyDownloads'], isFalse);
      expect(data['pushNotificationsEnabled'], isFalse);
      expect(data['aiCopilotEnabled'], isFalse);
    });

    test('PATCH rejects non-boolean app settings flags with 400', () async {
      final token = signToken('usr_01');
      final response = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'dataSaverMode': 'yes'}),
        ),
      );
      expect(response.statusCode, 400);
    });

    test('PATCH persists privacy preferences (privateSession, personalizationEnabled, saveListeningHistory, analyticsEnabled, aiModelTrainingOptIn)', () async {
      final token = signToken('usr_01');
      final response = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'privateSession': true,
            'personalizationEnabled': false,
            'saveListeningHistory': false,
            'analyticsEnabled': false,
            'aiModelTrainingOptIn': true,
          }),
        ),
      );

      expect(response.statusCode, 200);
      final body =
          jsonDecode(await response.readAsString()) as Map<String, Object?>;
      final data = body['data'] as Map<String, Object?>;
      expect(data['privateSession'], isTrue);
      expect(data['personalizationEnabled'], isFalse);
      expect(data['saveListeningHistory'], isFalse);
      expect(data['analyticsEnabled'], isFalse);
      expect(data['aiModelTrainingOptIn'], isTrue);
    });

    test(
      'PATCH persists privacy preferences (privateSession, personalizationEnabled, saveListeningHistory, analyticsEnabled, aiModelTrainingOptIn)',
      () async {
        final token = signToken('usr_01');
        final response = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'privateSession': true,
              'personalizationEnabled': false,
              'saveListeningHistory': false,
              'analyticsEnabled': false,
              'aiModelTrainingOptIn': true,
            }),
          ),
        );

        expect(response.statusCode, 200);
        final body =
            jsonDecode(await response.readAsString()) as Map<String, Object?>;
        final data = body['data'] as Map<String, Object?>;
        expect(data['privateSession'], isTrue);
        expect(data['personalizationEnabled'], isFalse);
        expect(data['saveListeningHistory'], isFalse);
        expect(data['analyticsEnabled'], isFalse);
        expect(data['aiModelTrainingOptIn'], isTrue);
      },
    );
  });
}
