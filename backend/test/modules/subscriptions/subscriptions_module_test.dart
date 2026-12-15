import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:cryptography/cryptography.dart' as crypto;
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemorySubscriptionsRepository implements SubscriptionsRepository {
  _InMemorySubscriptionsRepository({
    Map<String, SubscriptionRecord>? initial,
    Map<String, int>? monthlyStems,
  }) : _records = Map<String, SubscriptionRecord>.from(
         initial ?? const <String, SubscriptionRecord>{},
       ),
       _monthlyStems = Map<String, int>.from(
         monthlyStems ?? const <String, int>{},
       );

  final Map<String, SubscriptionRecord> _records;
  final Map<String, int> _monthlyStems;
  final List<PaymentTransactionRecord> _transactions =
      <PaymentTransactionRecord>[];

  @override
  Future<SubscriptionRecord?> findByUserId(String userId) async =>
      _records[userId];

  @override
  Future<SubscriptionRecord> upsertSubscription(
    SubscriptionRecord record,
  ) async {
    _records[record.userId] = record;
    return record;
  }

  @override
  Future<int> countMonthlyStemIsolations({
    required String userId,
    required DateTime monthStartUtc,
  }) async {
    return _monthlyStems[userId] ?? 0;
  }

  @override
  Future<PaymentTransactionRecord?> findTransactionById(
    String transactionId,
  ) async {
    for (final tx in _transactions) {
      if (tx.transactionId == transactionId) return tx;
    }
    return null;
  }

  @override
  Future<PaymentTransactionRecord?> findTransactionByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  }) async {
    for (final tx in _transactions) {
      if (tx.userId == userId && tx.idempotencyKey == idempotencyKey) return tx;
    }
    return null;
  }

  @override
  Future<PaymentTransactionRecord> createTransaction(
    PaymentTransactionRecord record,
  ) async {
    _transactions.add(record);
    return record;
  }

  @override
  Future<PaymentTransactionRecord> updateTransaction(
    PaymentTransactionRecord record,
  ) async {
    final idx = _transactions.indexWhere(
      (tx) => tx.transactionId == record.transactionId,
    );
    if (idx >= 0) {
      _transactions[idx] = record;
    }
    return record;
  }

  @override
  Future<List<PaymentTransactionRecord>> listTransactionsForUser({
    required String userId,
    int limit = 20,
  }) async {
    final owned = _transactions.where((tx) => tx.userId == userId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return owned.take(limit).toList(growable: false);
  }
}

class _InMemoryPrefsRepo implements UserPreferencesRepository {
  _InMemoryPrefsRepo(this._store);

  final Map<String, UserPreferencesModel> _store;

  @override
  Future<UserPreferencesModel?> findPreferencesByUserId(String userId) async =>
      _store[userId];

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
      audio: updatedAudio,
      updatedAt: DateTime.now().toUtc(),
    );
    _store[userId] = updated;
    return updated;
  }
}

class _StubStudioRepository implements StudioRepository {
  final List<StudioTaskRecord> tasks = <StudioTaskRecord>[];

  @override
  Future<CatalogTrackRecord?> findHiddenGemTrack() async => null;

  @override
  Future<List<CatalogTrackRecord>> fetchSelectableTracks({
    int limit = 12,
  }) async => const <CatalogTrackRecord>[];

  @override
  Future<CatalogTrackRecord?> findTrackById(String trackId) async => null;

  @override
  Future<List<CatalogTrackRecord>> fetchUserTasteSampleTracks(
    String userId, {
    int limit = 30,
  }) async => const <CatalogTrackRecord>[];

  @override
  Future<List<StudioTaskRecord>> fetchUserTasks({
    required String userId,
    int limit = 20,
  }) async => tasks.where((t) => t.userId == userId).take(limit).toList();

  @override
  Future<StudioTaskRecord?> findTaskById(String taskId) async => null;

  @override
  Future<StudioTaskRecord?> findByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  }) async => null;

  @override
  Future<StudioTaskRecord> saveTask(StudioTaskRecord record) async {
    tasks.add(record);
    return record;
  }

  @override
  Future<StudioTaskRecord> updateTask(StudioTaskRecord record) async => record;

  @override
  Future<bool> deleteTask({
    required String taskId,
    required String userId,
  }) async => false;
}

class _FakeStudioGateway implements StudioAiGateway {
  @override
  bool get isAudioEngineConfigured => true;

  @override
  bool get isStemEngineConfigured => true;

  @override
  String get providerName => 'test_studio_gateway';

  @override
  String get modelVersion => 'v1';

  @override
  Future<StudioGatewayResult> synthesizeAudio(
    StudioSynthesisRequest request,
  ) async {
    return const StudioGatewayResult(
      status: 'completed',
      provider: 'test_studio_gateway',
      modelVersion: 'v1',
      title: 'Test Synth',
    );
  }

  @override
  Future<StudioGatewayResult> isolateStems(StudioStemRequest request) async {
    return const StudioGatewayResult(
      status: 'completed',
      provider: 'test_studio_gateway',
      modelVersion: 'v1',
      title: 'Isolated Stems',
    );
  }

  @override
  Future<StudioGatewayResult?> fetchJobStatus(String externalJobId) async =>
      null;
}

class _StubSessionRepository implements SessionRepository {
  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async => null;

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => null;
}

void main() {
  const testSecret = 'test-signing-secret-subscriptions-only';
  late Handler handler;
  late _InMemorySubscriptionsRepository subRepo;

  String signToken(String userId) {
    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': 'ses_sub_01',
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

    subRepo = _InMemorySubscriptionsRepository(
      initial: <String, SubscriptionRecord>{
        'usr_expired': SubscriptionRecord(
          userId: 'usr_expired',
          planId: 'pro',
          status: 'trialing',
          billingCycle: 'annual',
          provider: 'cadence_trial',
          effectiveFrom: DateTime.now().toUtc().subtract(
            const Duration(days: 20),
          ),
          effectiveUntil: DateTime.now().toUtc().subtract(
            const Duration(days: 2),
          ),
          trialUsed: true,
          updatedAt: DateTime.now().toUtc().subtract(const Duration(days: 20)),
        ),
      },
      monthlyStems: <String, int>{'usr_capped': 3, 'usr_free': 1},
    );

    final subService = SubscriptionsService(subRepo);
    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: _StubSessionRepository(),
    );

    final prefsRepo = _InMemoryPrefsRepo(<String, UserPreferencesModel>{
      'usr_free': const UserPreferencesModel(userId: 'usr_free'),
      'usr_expired': const UserPreferencesModel(userId: 'usr_expired'),
    });
    final userRoutes = UserRoutes(
      authSessionService: authSessionService,
      preferencesController: UserPreferencesController(
        UserPreferencesService(prefsRepo, entitlementService: subService),
      ),
    );

    final studioService = StudioService(
      repository: _StubStudioRepository(),
      gateway: _FakeStudioGateway(),
      entitlementService: subService,
    );
    final studioRoutes = StudioRoutes(
      sessionService: authSessionService,
      controller: StudioController(
        service: studioService,
        sessionService: authSessionService,
      ),
    );

    final subRoutes = SubscriptionsRoutes(
      sessionService: authSessionService,
      controller: SubscriptionsController(
        service: subService,
        sessionService: authSessionService,
      ),
    );

    final registry = RouteRegistry(
      healthRoutes: HealthRoutes(HealthController(config: config)),
      usersRouter: userRoutes.router,
      studioRouter: studioRoutes.router,
      subscriptionsRouter: subRoutes.router,
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: registry,
      logSink: (_) {},
    ).buildHandler();
  });

  group('/api/v1/subscriptions catalog & authentication', () {
    test(
      'GET /plans returns guest-safe catalog and comparison matrix',
      () async {
        final res = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/subscriptions/plans'),
          ),
        );
        expect(res.statusCode, 200);
        final data =
            (jsonDecode(await res.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        final plans = data['plans'] as List<Object?>;
        expect(plans.length, 3);
        expect((data['comparisonMatrix'] as List<Object?>).length, 4);
        expect(data['currentSubscription'], isNull);
      },
    );

    test('rejects unauthenticated requests across protected subscription endpoints with 401', () async {
      final calls = <Request>[
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/me'),
        ),
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/subscriptions/entitlements/check?feature=hires_audio',
          ),
        ),
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/trial'),
          body: jsonEncode(<String, Object?>{'billingCycle': 'annual'}),
        ),
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/cancel'),
          body: jsonEncode(<String, Object?>{'confirm': true}),
        ),
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/checkout'),
          body: jsonEncode(<String, Object?>{
            'planId': 'pro',
            'billingCycle': 'annual',
          }),
        ),
      ];
      for (final req in calls) {
        final res = await handler(req);
        expect(res.statusCode, 401, reason: '${req.method} ${req.url}');
      }
    });
  });

  group('/api/v1/subscriptions lifecycle & validation', () {
    test('trial activation works once, rejects tampering (400), rejects duplicate (409), and supports confirmed cancel', () async {
      final token = signToken('usr_free');

      // Reject client-supplied entitlement tampering (SRS §12.4).
      final tamperRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/trial'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'billingCycle': 'annual',
            'status': 'active',
          }),
        ),
      );
      expect(tamperRes.statusCode, 400);

      // Start legitimate 14-day Pro trial.
      final trialRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/trial'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'billingCycle': 'annual'}),
        ),
      );
      expect(trialRes.statusCode, 201);
      final trialData =
          (jsonDecode(await trialRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(trialData['planId'], 'pro');
      expect(trialData['status'], 'trialing');
      expect(trialData['isPremium'], isTrue);
      expect(trialData['trialUsed'], isTrue);
      expect(trialData['trialEligible'], isFalse);

      // Duplicate trial blocked with 409.
      final dupRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/trial'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'billingCycle': 'annual'}),
        ),
      );
      expect(dupRes.statusCode, 409);

      // Cancel without confirm:true rejected with 400.
      final badCancelRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/cancel'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'confirm': false}),
        ),
      );
      expect(badCancelRes.statusCode, 400);

      // Confirmed immediate cancel reverts to Free and keeps trialUsed=true.
      final cancelRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/cancel'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'confirm': true,
            'immediate': true,
          }),
        ),
      );
      expect(cancelRes.statusCode, 200);
      final cancelData =
          (jsonDecode(await cancelRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(cancelData['planId'], 'free');
      expect(cancelData['isPremium'], isFalse);
      expect(cancelData['trialUsed'], isTrue);
      expect(cancelData['trialEligible'], isFalse);
    });

    test('expired entitlement automatically reverts to free and checkout returns 503 when payment provider is unconfigured', () async {
      final token = signToken('usr_expired');
      final meRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/me'),
          headers: <String, String>{'authorization': 'Bearer $token'},
        ),
      );
      expect(meRes.statusCode, 200);
      final meData =
          (jsonDecode(await meRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(meData['planId'], 'free');
      expect(meData['status'], 'expired');
      expect(meData['isPremium'], isFalse);

      final checkoutRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/checkout'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'planId': 'studio',
            'billingCycle': 'monthly',
          }),
        ),
      );
      expect(checkoutRes.statusCode, 503);
    });
  });

  group(
    'Backend premium authorization enforcement (SRS FR-SUB-02, BR-016)',
    () {
      test('PATCH /api/v1/users/me/preferences blocks Hi-Res audio for Free (403) and allows Pro (200)', () async {
        final token = signToken('usr_free');

        // Free user requesting Hi-Res audio is blocked server-side with 403.
        final deniedRes = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'audio': <String, Object?>{'streamingQuality': 'hires'},
            }),
          ),
        );
        expect(deniedRes.statusCode, 403);
        final deniedBody =
            jsonDecode(await deniedRes.readAsString()) as Map<String, Object?>;
        expect(
          (deniedBody['error'] as Map<String, Object?>)['code'],
          'premium_required',
        );

        // Activate Pro trial via trusted backend endpoint.
        final trialRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/subscriptions/trial'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{'billingCycle': 'annual'}),
          ),
        );
        expect(trialRes.statusCode, 201);

        // Now Hi-Res audio succeeds with 200.
        final allowedRes = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/users/me/preferences'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'audio': <String, Object?>{'streamingQuality': 'hires'},
            }),
          ),
        );
        expect(allowedRes.statusCode, 200);
      });

      test('POST /api/v1/studio/stems enforces Free-tier 3/month limit with 403 and unlocks unlimited for Pro', () async {
        final token = signToken('usr_capped');

        // usr_capped already has 3 monthly stems on Free tier -> 403.
        final deniedRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/studio/stems'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'prompt': 'Isolate warm analog synth vocals',
              'selectedStems': <String>['vocals', 'drums'],
            }),
          ),
        );
        expect(deniedRes.statusCode, 403);

        // Start Pro trial -> unlimited stems -> 201.
        final trialRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/subscriptions/trial'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{'billingCycle': 'annual'}),
          ),
        );
        expect(trialRes.statusCode, 201);

        final allowedRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/studio/stems'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'prompt': 'Isolate warm analog synth vocals',
              'selectedStems': <String>['vocals', 'drums'],
            }),
          ),
        );
        expect(allowedRes.statusCode, 201);
      });
    },
  );

  group('Checkout PCI safety, transactions, and HMAC webhook verification', () {
    Future<String> signWebhook(String body, String secret) async {
      final mac = await crypto.Hmac.sha256().calculateMac(
        utf8.encode(body),
        secretKey: crypto.SecretKey(utf8.encode(secret)),
      );
      final buffer = StringBuffer();
      for (final b in mac.bytes) {
        buffer.write(b.toRadixString(16).padLeft(2, '0'));
      }
      return buffer.toString();
    }

    test(
      'rejects raw card fields (400) and client-claimed payment status (400)',
      () async {
        final token = signToken('usr_free');

        final rawCardRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/subscriptions/checkout'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'planId': 'pro',
              'billingCycle': 'annual',
              'paymentMethod': 'card',
              'cardNumber': '4111111111111111',
            }),
          ),
        );
        expect(rawCardRes.statusCode, 400);
        final rawCardBody =
            jsonDecode(await rawCardRes.readAsString()) as Map<String, Object?>;
        expect(
          (rawCardBody['error'] as Map<String, Object?>)['code'],
          'raw_card_data_prohibited',
        );

        final fakeStatusRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/subscriptions/checkout'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'planId': 'pro',
              'billingCycle': 'annual',
              'status': 'completed',
            }),
          ),
        );
        expect(fakeStatusRes.statusCode, 400);
      },
    );

    test('configured gateway creates idempotent pending transaction and only signed HMAC webhook activates or refunds entitlement', () async {
      const webhookSecret = 'whsec_test_cadence_webhook_secret';
      final env = EnvironmentConfig.fromMap(const <String, String>{
        'APP_ENV': 'test',
        'JWT_SECRET': testSecret,
      });
      final config = AppConfig.fromEnvironment(env);
      final configuredRepo = _InMemorySubscriptionsRepository();
      final configuredService = SubscriptionsService(
        configuredRepo,
        paymentProviderName: 'stripe',
        paymentWebhookSecret: webhookSecret,
      );
      final authSessionService = AuthSessionService(
        tokenService: JwtTokenService(config.security),
        sessionRepository: _StubSessionRepository(),
      );
      final configuredHandler = ApiRouter(
        config: config,
        routeRegistry: RouteRegistry(
          healthRoutes: HealthRoutes(HealthController(config: config)),
          subscriptionsRouter: SubscriptionsRoutes(
            sessionService: authSessionService,
            controller: SubscriptionsController(
              service: configuredService,
              sessionService: authSessionService,
            ),
          ).router,
        ),
        logSink: (_) {},
      ).buildHandler();

      final tokenU1 = signToken('usr_pay_1');
      final tokenU2 = signToken('usr_pay_2');

      // 1. Checkout creates a pending transaction (does NOT grant premium yet).
      final checkoutBody = jsonEncode(<String, Object?>{
        'planId': 'studio',
        'billingCycle': 'annual',
        'paymentMethod': 'google_play',
        'billingCountry': 'US',
        'billingPostalCode': '10001',
        'idempotencyKey': 'idem_checkout_001',
      });
      final checkoutRes = await configuredHandler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/checkout'),
          headers: <String, String>{
            'authorization': 'Bearer $tokenU1',
            'content-type': 'application/json',
          },
          body: checkoutBody,
        ),
      );
      expect(checkoutRes.statusCode, 201);
      final txData =
          (jsonDecode(await checkoutRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final txId = txData['transactionId'] as String;
      expect(txData['status'], 'pending_provider_verification');
      expect(txData['replayed'], isFalse);

      // 2. Idempotent retry replays existing transaction with HTTP 200.
      final replayRes = await configuredHandler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/checkout'),
          headers: <String, String>{
            'authorization': 'Bearer $tokenU1',
            'content-type': 'application/json',
          },
          body: checkoutBody,
        ),
      );
      expect(replayRes.statusCode, 200);
      final replayData =
          (jsonDecode(await replayRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(replayData['transactionId'], txId);
      expect(replayData['replayed'], isTrue);

      // 3. User is STILL Free before webhook verification.
      final beforeWebhookMe = await configuredHandler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/me'),
          headers: <String, String>{'authorization': 'Bearer $tokenU1'},
        ),
      );
      expect(
        ((jsonDecode(await beforeWebhookMe.readAsString())
                as Map<String, Object?>)['data']
            as Map<String, Object?>)['isPremium'],
        isFalse,
      );

      // 4. Unsigned / bad signature webhook rejected with 401.
      final succeededPayload = jsonEncode(<String, Object?>{
        'transactionId': txId,
        'eventType': 'payment.succeeded',
        'providerReference': 'pi_live_001',
      });
      final badSigRes = await configuredHandler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/webhook'),
          headers: const <String, String>{
            'content-type': 'application/json',
            'x-cadence-signature': 'deadbeef',
          },
          body: succeededPayload,
        ),
      );
      expect(badSigRes.statusCode, 401);

      // 5. Valid HMAC-SHA256 webhook activates Studio entitlement.
      final validSig = await signWebhook(succeededPayload, webhookSecret);
      final okWebhookRes = await configuredHandler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/webhook'),
          headers: <String, String>{
            'content-type': 'application/json',
            'x-cadence-signature': validSig,
          },
          body: succeededPayload,
        ),
      );
      expect(okWebhookRes.statusCode, 200);
      final webhookData =
          (jsonDecode(await okWebhookRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(
        (webhookData['transaction'] as Map<String, Object?>)['status'],
        'completed',
      );
      expect(
        (webhookData['subscription'] as Map<String, Object?>)['planId'],
        'studio',
      );

      // 6. Owner isolation on GET /transactions (usr_pay_2 sees 0 items).
      final u2TxRes = await configuredHandler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/transactions'),
          headers: <String, String>{'authorization': 'Bearer $tokenU2'},
        ),
      );
      expect(u2TxRes.statusCode, 200);
      expect(
        ((jsonDecode(await u2TxRes.readAsString())
                as Map<String, Object?>)['data']
            as Map<String, Object?>)['count'],
        0,
      );

      // 7. Signed refund webhook revokes entitlement back to free.
      final refundPayload = jsonEncode(<String, Object?>{
        'transactionId': txId,
        'eventType': 'payment.refunded',
      });
      final refundSig = await signWebhook(refundPayload, webhookSecret);
      final refundRes = await configuredHandler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/subscriptions/webhook'),
          headers: <String, String>{
            'content-type': 'application/json',
            'x-cadence-signature': refundSig,
          },
          body: refundPayload,
        ),
      );
      expect(refundRes.statusCode, 200);
      final refundData =
          (jsonDecode(await refundRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(
        (refundData['subscription'] as Map<String, Object?>)['planId'],
        'free',
      );
    });
  });
}
