import 'dart:convert';
import 'dart:typed_data';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryStudioStore implements StudioRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final List<StudioTaskRecord> tasks = <StudioTaskRecord>[];
  final List<CatalogTrackRecord> tracks = <CatalogTrackRecord>[];
  final Map<String, List<CatalogTrackRecord>> userTasteSamples =
      <String, List<CatalogTrackRecord>>{};

  @override
  Future<List<StudioTaskRecord>> fetchUserTasks({
    required String userId,
    int limit = 20,
  }) async {
    final owned = tasks.where((t) => t.userId == userId).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return owned.take(limit).toList(growable: false);
  }

  @override
  Future<StudioTaskRecord?> findTaskById(String taskId) async {
    for (final t in tasks) {
      if (t.taskId == taskId) return t;
    }
    return null;
  }

  @override
  Future<StudioTaskRecord?> findByIdempotencyKey({
    required String userId,
    required String idempotencyKey,
  }) async {
    for (final t in tasks) {
      if (t.userId == userId && t.idempotencyKey == idempotencyKey) {
        return t;
      }
    }
    return null;
  }

  @override
  Future<StudioTaskRecord> saveTask(StudioTaskRecord task) async {
    tasks.add(task);
    return task;
  }

  @override
  Future<StudioTaskRecord> updateTask(StudioTaskRecord task) async {
    final index = tasks.indexWhere((t) => t.taskId == task.taskId);
    if (index >= 0) {
      tasks[index] = task;
    } else {
      tasks.add(task);
    }
    return task;
  }

  @override
  Future<bool> deleteTask({
    required String taskId,
    required String userId,
  }) async {
    final before = tasks.length;
    tasks.removeWhere((t) => t.taskId == taskId && t.userId == userId);
    return tasks.length < before;
  }

  @override
  Future<CatalogTrackRecord?> findTrackById(String trackId) async {
    for (final t in tracks) {
      if (t.trackId == trackId) return t;
    }
    return null;
  }

  @override
  Future<List<CatalogTrackRecord>> fetchSelectableTracks({
    int limit = 12,
  }) async {
    return tracks.take(limit).toList(growable: false);
  }

  @override
  Future<CatalogTrackRecord?> findHiddenGemTrack() async {
    return tracks.isNotEmpty ? tracks.first : null;
  }

  @override
  Future<List<CatalogTrackRecord>> fetchUserTasteSampleTracks(
    String userId, {
    int limit = 30,
  }) async {
    return (userTasteSamples[userId] ?? const <CatalogTrackRecord>[])
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

class _InMemoryMediaStore implements MediaRepository {
  final Map<String, MediaRecord> records = <String, MediaRecord>{};
  final Map<String, Uint8List> blobs = <String, Uint8List>{};

  @override
  Future<MediaRecord> storeMedia({
    required String mediaId,
    required String ownerId,
    required String fileName,
    required String mimeType,
    required String purpose,
    required Uint8List bytes,
    required DateTime createdAt,
  }) async {
    final record = MediaRecord(
      mediaId: mediaId,
      gridFsFileId: 'gfs_$mediaId',
      ownerId: ownerId,
      fileName: fileName,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      purpose: purpose,
      createdAt: createdAt,
    );
    records[mediaId] = record;
    blobs[mediaId] = bytes;
    return record;
  }

  @override
  Future<MediaRecord?> findMediaById(String mediaId) async => records[mediaId];

  @override
  Future<MediaStreamPayload?> readMediaStream(String mediaId) async {
    final record = records[mediaId];
    final bytes = blobs[mediaId];
    if (record == null || bytes == null) return null;
    return MediaStreamPayload(record: record, bytes: bytes);
  }
}

class _ConfigurableStudioGateway implements StudioAiGateway {
  _ConfigurableStudioGateway({this.configured = false});

  bool configured;
  bool returnAsyncQueuedStems = false;
  int synthesizeCallCount = 0;
  int stemCallCount = 0;
  int statusPollCount = 0;

  @override
  bool get isAudioEngineConfigured => configured;

  @override
  bool get isStemEngineConfigured => configured;

  @override
  String get providerName => configured ? 'python_agent' : 'unconfigured';

  @override
  String get modelVersion => configured ? 'cadence-audio-v1' : 'none';

  @override
  Future<StudioGatewayResult> synthesizeAudio(
    StudioSynthesisRequest request,
  ) async {
    synthesizeCallCount++;
    if (!configured) {
      throw const ServiceUnavailableException(
        'Audio synthesis backend is not configured on this server.',
        'audio_engine_not_configured',
      );
    }
    return StudioGatewayResult(
      status: 'completed',
      provider: providerName,
      modelVersion: modelVersion,
      title: 'Neon Rain Synthesis',
      audioUrl: 'https://cdn.cadence.local/studio/${request.requestId}.mp3',
      mediaId: 'med_${request.requestId}',
    );
  }

  @override
  Future<StudioGatewayResult> isolateStems(StudioStemRequest request) async {
    stemCallCount++;
    if (!configured) {
      throw const ServiceUnavailableException(
        'Stem isolation backend is not configured on this server.',
        'stem_engine_not_configured',
      );
    }
    if (returnAsyncQueuedStems) {
      return StudioGatewayResult(
        status: 'queued',
        provider: providerName,
        modelVersion: modelVersion,
        externalJobId: 'ext_job_${request.requestId}',
      );
    }
    return StudioGatewayResult(
      status: 'completed',
      provider: providerName,
      modelVersion: modelVersion,
      stems: const <String, String>{
        'vocals': 'https://cdn.cadence.local/stems/vocals.mp3',
        'drums': 'https://cdn.cadence.local/stems/drums.mp3',
      },
    );
  }

  @override
  Future<StudioGatewayResult?> fetchJobStatus(String externalJobId) async {
    statusPollCount++;
    return StudioGatewayResult(
      status: 'completed',
      provider: providerName,
      modelVersion: modelVersion,
      externalJobId: externalJobId,
      audioMimeType: 'audio/mpeg',
      stemAudioBytes: <String, Uint8List>{
        'vocals': Uint8List.fromList(<int>[1, 2, 3, 4]),
        'drums': Uint8List.fromList(<int>[5, 6, 7, 8]),
      },
    );
  }
}

void main() {
  const testSecret = 'test-signing-secret-for-studio-module';
  late _InMemoryStudioStore store;
  late _InMemoryMediaStore mediaStore;
  late _ConfigurableStudioGateway gateway;
  late String userAToken;
  late String userBToken;
  late Handler handler;

  setUp(() {
    const security = SecurityConfig(
      jwtSecret: testSecret,
      accessTokenExpiry: '15m',
      refreshTokenExpiry: '30d',
      corsAllowedOrigins: <String>['*'],
    );
    const aiConfig = AiProviderConfig(provider: 'auto', rateLimitPerMinute: 3);
    const config = AppConfig(
      environment: 'test',
      host: '127.0.0.1',
      port: 8080,
      mongodbUri: 'mongodb://127.0.0.1:27017',
      mongodbDatabase: 'cadence_ai_test',
      gridFsBucketName: 'cadence_media_test',
      security: security,
      email: EmailConfig(
        host: '',
        port: 587,
        username: '',
        password: '',
        fromAddress: '',
      ),
      ai: aiConfig,
    );

    store = _InMemoryStudioStore();
    store.users['usr_a'] = const AuthUserRecord(
      userId: 'usr_a',
      email: 'alice@cadence.ai',
      displayName: 'Alice',
      role: 'listener',
      accountStatus: 'active',
    );
    store.users['usr_b'] = const AuthUserRecord(
      userId: 'usr_b',
      email: 'bob@cadence.ai',
      displayName: 'Bob',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses_a'] = AuthSessionRecord(
      sessionId: 'ses_a',
      userId: 'usr_a',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    store.sessions['ses_b'] = AuthSessionRecord(
      sessionId: 'ses_b',
      userId: 'usr_b',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );

    const gemTrack = CatalogTrackRecord(
      trackId: 'trk_gem_1',
      title: 'Quantum Horizon',
      artistId: 'art_sora',
      artistName: 'Sora Vance',
      albumTitle: 'Ambient Skies',
      audioUrl: 'https://cdn.cadence.local/quantum-horizon.mp3',
      durationSeconds: 210,
      bpm: 112,
      genres: <String>['Ambient', 'Electronic'],
    );
    store.tracks.add(gemTrack);
    store.userTasteSamples['usr_a'] = const <CatalogTrackRecord>[gemTrack];

    final jwt = JwtTokenService(security);
    userAToken = jwt.issueAccessToken(
      userId: 'usr_a',
      sessionId: 'ses_a',
      role: 'listener',
    );
    userBToken = jwt.issueAccessToken(
      userId: 'usr_b',
      sessionId: 'ses_b',
      role: 'listener',
    );

    mediaStore = _InMemoryMediaStore();
    gateway = _ConfigurableStudioGateway(configured: false);
    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
    );
    final studioService = StudioService(
      repository: store,
      gateway: gateway,
      mediaRepository: mediaStore,
      config: aiConfig,
    );
    final studioRoutes = StudioRoutes(
      sessionService: sessionService,
      controller: StudioController(
        service: studioService,
        sessionService: sessionService,
      ),
    );
    final healthRoutes = HealthRoutes(
      HealthController(
        config: config,
        databaseHealthCheck: DatabaseHealthCheck(
          MongoConnection.fromConfig(config),
        ),
      ),
    );

    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: healthRoutes,
        studioRouter: studioRoutes.router,
      ),
    ).buildHandler();
  });

  group('GET /api/v1/studio/overview', () {
    test('guest receives truthful unconfigured capabilities and hidden gem without private data', () async {
      final res = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/studio/overview')),
      );
      expect(res.statusCode, 200);
      final body = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      final caps = data['capabilities'] as Map<String, dynamic>;
      final taste = data['tasteProfile'] as Map<String, dynamic>;

      expect(data['isAuthenticated'], isFalse);
      expect(caps['audioSynthesisAvailable'], isFalse);
      expect(taste['hasProfileData'], isFalse);
      expect((data['hiddenGem'] as Map<String, dynamic>)['id'], 'trk_gem_1');
      expect(data['recentTasks'], isEmpty);
    });

    test('authenticated user receives computed taste profile from real listening samples', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/studio/overview'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(res.statusCode, 200);
      final body = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      final taste = data['tasteProfile'] as Map<String, dynamic>;

      expect(data['isAuthenticated'], isTrue);
      expect(taste['hasProfileData'], isTrue);
      expect(taste['sampleCount'], 1);
      expect(taste['electronicResonance'], 100);
    });
  });

  group('POST /api/v1/studio/synthesize', () {
    test('rejects unauthenticated requests with 401 and invalid parameters with 400', () async {
      final unauth = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/synthesize'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{'prompt': 'brooding synthwave'}),
        ),
      );
      expect(unauth.statusCode, 401);

      final shortPrompt = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/synthesize'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'prompt': 'ab'}),
        ),
      );
      expect(shortPrompt.statusCode, 400);

      final badBpm = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/synthesize'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'prompt': 'brooding synthwave drive',
            'bpm': 280,
          }),
        ),
      );
      expect(badBpm.statusCode, 400);

      final badSpatial = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/synthesize'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'prompt': 'brooding synthwave drive',
            'spatialStage': 'invalid_stage',
          }),
        ),
      );
      expect(badSpatial.statusCode, 400);
    });

    test('never simulates audio generation when audio engine is unconfigured (returns 503 and logs failed task)', () async {
      final res = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/synthesize'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'prompt': 'rainy cyberpunk synthwave drive',
            'moods': <String>['Dark Synth'],
            'bpm': 122,
          }),
        ),
      );
      expect(res.statusCode, 503);
      expect(store.tasks, hasLength(1));
      expect(store.tasks.first.status, 'failed');
      expect(store.tasks.first.errorCode, 'audio_engine_not_configured');
      expect(store.tasks.first.outputAudioUrl, isNull);
    });

    test('persists real completed synthesis, honors BR-011 idempotency, enforces rate limits & owner isolation', () async {
      gateway.configured = true;

      final createRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/synthesize'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
            'idempotency-key': 'idem_studio_1',
          },
          body: jsonEncode(<String, Object?>{
            'prompt': 'rainy cyberpunk synthwave drive',
            'moods': <String>['Dark Synth'],
            'bpm': 122,
            'musicalKey': 'C Minor',
            'durationSeconds': 60,
            'saturation': 82,
            'spatialStage': 'nearfield_studio',
            'atmosphereSpace': 'punchy_drum_room',
            'listeningContext': 'Midnight Sprint',
          }),
        ),
      );
      expect(createRes.statusCode, 201);
      final body1 =
          jsonDecode(await createRes.readAsString()) as Map<String, dynamic>;
      final task1 =
          (body1['data'] as Map<String, dynamic>)['task']
              as Map<String, dynamic>;
      final taskId = task1['id'] as String;
      expect(task1['status'], 'completed');
      expect(task1['audioUrl'], isNotEmpty);
      expect(task1['saturation'], 82);
      expect(task1['spatialStage'], 'nearfield_studio');
      expect(task1['atmosphereSpace'], 'punchy_drum_room');
      expect(task1['listeningContext'], 'Midnight Sprint');

      // Idempotent replay returns 200 without invoking gateway a second time.
      final replayRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/synthesize'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
            'idempotency-key': 'idem_studio_1',
          },
          body: jsonEncode(<String, Object?>{
            'prompt': 'rainy cyberpunk synthwave drive',
            'moods': <String>['Dark Synth'],
            'bpm': 122,
          }),
        ),
      );
      expect(replayRes.statusCode, 200);
      expect(gateway.synthesizeCallCount, 1);

      // User B cannot read or delete User A's studio task.
      final forbiddenGet = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/studio/tasks/$taskId'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(forbiddenGet.statusCode, 403);

      final forbiddenDelete = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost/api/v1/studio/tasks/$taskId'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(forbiddenDelete.statusCode, 403);

      // Rate limit (3/min) triggers 429 on 4th distinct request.
      for (var i = 0; i < 2; i++) {
        final ok = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/studio/synthesize'),
            headers: <String, String>{
              'authorization': 'Bearer $userAToken',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{'prompt': 'synth pad test $i'}),
          ),
        );
        expect(ok.statusCode, 201);
      }
      final throttled = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/synthesize'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'prompt': 'fourth prompt over limit',
          }),
        ),
      );
      expect(throttled.statusCode, 429);

      // Owner can delete their own task.
      final okDelete = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost/api/v1/studio/tasks/$taskId'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(okDelete.statusCode, 200);
    });
  });

  group('POST /api/v1/studio/stems', () {
    test('returns 404 for unknown track, 503 when unconfigured, and 201 when configured', () async {
      final missing = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/stems'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'trackId': 'missing_trk'}),
        ),
      );
      expect(missing.statusCode, 404);

      final unconfigured = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/stems'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'trackId': 'trk_gem_1'}),
        ),
      );
      expect(unconfigured.statusCode, 503);

      gateway.configured = true;
      final ok = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/stems'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'trackId': 'trk_gem_1'}),
        ),
      );
      expect(ok.statusCode, 201);
    });

    test('supports async 202 queued job, GridFS persistence on status poll, and owner-only cancellation', () async {
      gateway.configured = true;
      gateway.returnAsyncQueuedStems = true;

      final queuedRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/stems'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_gem_1',
            'selectedStems': <String>['vocals', 'drums'],
          }),
        ),
      );
      expect(queuedRes.statusCode, 202);
      final queuedBody =
          jsonDecode(await queuedRes.readAsString()) as Map<String, dynamic>;
      final queuedTask =
          (queuedBody['data'] as Map<String, dynamic>)['task']
              as Map<String, dynamic>;
      final taskId = queuedTask['id'] as String;
      expect(queuedTask['status'], 'queued');

      // Polling transitions job to completed and stores binary stems in GridFS.
      final pollRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/studio/tasks/$taskId'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(pollRes.statusCode, 200);
      final pollBody =
          jsonDecode(await pollRes.readAsString()) as Map<String, dynamic>;
      final completedTask =
          (pollBody['data'] as Map<String, dynamic>)['task']
              as Map<String, dynamic>;
      final stems = completedTask['stems'] as Map<String, dynamic>;
      final stemMediaIds =
          completedTask['stemMediaIds'] as Map<String, dynamic>;

      expect(completedTask['status'], 'completed');
      expect(stems['vocals'], startsWith('/api/v1/media/'));
      expect(stems['drums'], startsWith('/api/v1/media/'));
      expect(mediaStore.records.length, 2);
      expect(
        mediaStore.records[stemMediaIds['vocals']]?.purpose,
        'studio_stem',
      );

      // Submit a second queued job to test cancel endpoint & ownership.
      final queuedRes2 = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/stems'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'prompt': 'analog modular drum and bass stems',
            'selectedStems': <String>['drums', 'bass'],
          }),
        ),
      );
      expect(queuedRes2.statusCode, 202);
      final task2Id =
          (((jsonDecode(await queuedRes2.readAsString())
                          as Map<String, dynamic>)['data']
                      as Map<String, dynamic>)['task']
                  as Map<String, dynamic>)['id']
              as String;

      final forbiddenCancel = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/tasks/$task2Id/cancel'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(forbiddenCancel.statusCode, 403);

      final okCancel = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/tasks/$task2Id/cancel'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(okCancel.statusCode, 200);

      final duplicateCancel = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/studio/tasks/$task2Id/cancel'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(duplicateCancel.statusCode, 409);
    });
  });
}
