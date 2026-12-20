import 'dart:convert';
import 'dart:typed_data';

import 'package:cadence_ai_backend/backend.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryUserProfileRepository implements UserProfileRepository {
  _InMemoryUserProfileRepository(this._store);

  final Map<String, UserProfileModel> _store;

  @override
  Future<UserProfileModel?> findProfileByUserId(String userId) async {
    return _store[userId];
  }

  @override
  Future<UserProfileModel?> updateProfile({
    required String userId,
    required UpdateProfileDto update,
  }) async {
    final existing = _store[userId];
    if (existing == null) return null;

    final updated = UserProfileModel(
      userId: existing.userId,
      email: existing.email,
      displayName: update.displayName ?? existing.displayName,
      handle: update.handle ?? existing.handle,
      bio: update.hasBio ? update.bio : existing.bio,
      avatarUrl: update.hasAvatarUrl ? update.avatarUrl : existing.avatarUrl,
      role: existing.role,
      accountStatus: existing.accountStatus,
      isEmailVerified: existing.isEmailVerified,
      onboardingCompleted: existing.onboardingCompleted,
      planLabel: existing.planLabel,
      favoriteGenres: update.favoriteGenres ?? existing.favoriteGenres,
      stats: existing.stats,
      playlists: existing.playlists,
      recentActivity: existing.recentActivity,
      createdAt: existing.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );
    _store[userId] = updated;
    return updated;
  }
}

class _InMemoryMediaRepository implements MediaRepository {
  final Map<String, MediaRecord> _records = <String, MediaRecord>{};
  final Map<String, Uint8List> _blobs = <String, Uint8List>{};

  void seed(MediaRecord record, Uint8List bytes) {
    _records[record.mediaId] = record;
    _blobs[record.mediaId] = bytes;
  }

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
      gridFsFileId: 'grid_$mediaId',
      ownerId: ownerId,
      fileName: fileName,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      purpose: purpose,
      createdAt: createdAt,
    );
    _records[mediaId] = record;
    _blobs[mediaId] = bytes;
    return record;
  }

  @override
  Future<MediaRecord?> findMediaById(String mediaId) async => _records[mediaId];

  @override
  Future<MediaStreamPayload?> readMediaStream(String mediaId) async {
    final record = _records[mediaId];
    final bytes = _blobs[mediaId];
    if (record == null || bytes == null) return null;
    return MediaStreamPayload(record: record, bytes: bytes);
  }
}

class _StubPreferencesRepository implements UserPreferencesRepository {
  @override
  Future<UserPreferencesModel?> findPreferencesByUserId(String userId) async =>
      null;

  @override
  Future<UserPreferencesModel?> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  }) async => null;
}

class _StubSessionRepository implements SessionRepository {
  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async => null;

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => null;
}

void main() {
  const testSecret = 'test-signing-secret-user-profile-module';
  late Handler handler;
  late _InMemoryUserProfileRepository profileRepo;
  late _InMemoryMediaRepository mediaRepo;

  String signToken(String userId) {
    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': 'ses_profile_01',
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

    mediaRepo = _InMemoryMediaRepository();
    mediaRepo.seed(
      MediaRecord(
        mediaId: 'med_avatar_1',
        gridFsFileId: 'grid_avatar_1',
        ownerId: 'usr_alice',
        fileName: 'alice.png',
        mimeType: 'image/png',
        sizeBytes: 4,
        purpose: 'profile_avatar',
        createdAt: DateTime.utc(2026, 3, 12),
      ),
      Uint8List.fromList(<int>[137, 80, 78, 71]),
    );
    mediaRepo.seed(
      MediaRecord(
        mediaId: 'med_bob_avatar',
        gridFsFileId: 'grid_bob_avatar',
        ownerId: 'usr_bob',
        fileName: 'bob.png',
        mimeType: 'image/png',
        sizeBytes: 4,
        purpose: 'profile_avatar',
        createdAt: DateTime.utc(2026, 3, 12),
      ),
      Uint8List.fromList(<int>[137, 80, 78, 71]),
    );
    mediaRepo.seed(
      MediaRecord(
        mediaId: 'med_alice_audio',
        gridFsFileId: 'grid_alice_audio',
        ownerId: 'usr_alice',
        fileName: 'track.mp3',
        mimeType: 'audio/mpeg',
        sizeBytes: 4,
        purpose: 'audio_track',
        createdAt: DateTime.utc(2026, 3, 12),
      ),
      Uint8List.fromList(<int>[1, 2, 3, 4]),
    );

    profileRepo = _InMemoryUserProfileRepository(<String, UserProfileModel>{
      'usr_alice': UserProfileModel(
        userId: 'usr_alice',
        email: 'alice@cadence.ai',
        displayName: 'Alice Vance',
        handle: 'alice.vance',
        bio: 'Late-night synthwave collector',
        isEmailVerified: true,
        onboardingCompleted: true,
        planLabel: 'Free Listener',
        favoriteGenres: const <String>['Synthwave', 'Ambient'],
        stats: const ProfileStatsModel(
          playlistsCount: 4,
          likedTracksCount: 27,
          followedArtistsCount: 6,
          savedAlbumsCount: 3,
          aiTasksCount: 5,
          totalPlaysCount: 42,
          totalMinutesListened: 185,
        ),
        playlists: <ProfilePlaylistPreview>[
          ProfilePlaylistPreview(
            id: 'pl_1',
            title: 'Midnight Focus',
            trackCount: 12,
            visibility: 'private',
            updatedAt: DateTime.utc(2026, 3, 10),
          ),
        ],
        recentActivity: <ProfileActivityItem>[
          ProfileActivityItem(
            id: 'ai_1',
            kind: 'ai_studio',
            title: 'Warm lo-fi piano loop',
            subtitle: 'generation • completed',
            timestamp: DateTime.utc(2026, 3, 12, 14),
          ),
        ],
        createdAt: DateTime.utc(2025, 11, 1),
      ),
      'usr_bob': const UserProfileModel(
        userId: 'usr_bob',
        email: 'bob@cadence.ai',
        displayName: 'Bob Private',
        handle: 'bob.private',
        stats: ProfileStatsModel(playlistsCount: 99, likedTracksCount: 500),
      ),
    });

    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: _StubSessionRepository(),
    );

    final userRoutes = UserRoutes(
      authSessionService: authSessionService,
      preferencesController: UserPreferencesController(
        UserPreferencesService(_StubPreferencesRepository()),
      ),
      profileController: UserProfileController(
        UserProfileService(profileRepo, mediaRepository: mediaRepo),
      ),
    );

    final mediaRoutes = MediaRoutes(
      sessionService: authSessionService,
      controller: MediaController(
        service: MediaService(mediaRepo, config: const GridFsConfig()),
      ),
    );

    final apiRouter = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(
          HealthController(
            config: config,
            databaseHealthCheck: DatabaseHealthCheck(
              MongoConnection.fromConfig(config),
            ),
          ),
        ),
        usersRouter: userRoutes.router,
        mediaRouter: mediaRoutes.router,
      ),
    );
    handler = apiRouter.buildHandler();
  });

  group('GET /api/v1/users/me', () {
    test('rejects unauthenticated requests with 401', () async {
      final response = await handler(
        Request('GET', Uri.parse('http://localhost:8080/api/v1/users/me')),
      );
      expect(response.statusCode, 401);
    });

    test('returns authenticated user profile & real stats with strict owner isolation', () async {
      final token = signToken('usr_alice');
      final response = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/users/me'),
          headers: <String, String>{'authorization': 'Bearer $token'},
        ),
      );

      expect(response.statusCode, 200);
      final body = jsonDecode(await response.readAsString()) as Map;
      expect(body['success'], isTrue);

      final data = body['data'] as Map<String, dynamic>;
      expect(data['userId'], 'usr_alice');
      expect(data['email'], 'alice@cadence.ai');
      expect(data['displayName'], 'Alice Vance');
      expect(data['handle'], 'alice.vance');
      expect(data['bio'], 'Late-night synthwave collector');
      expect(data['planLabel'], 'Free Listener');
      expect(data['isEmailVerified'], isTrue);
      expect(data.containsKey('passwordHash'), isFalse);

      final stats = data['stats'] as Map<String, dynamic>;
      expect(stats['playlistsCount'], 4);
      expect(stats['likedTracksCount'], 27);
      expect(stats['followedArtistsCount'], 6);
      expect(stats['savedAlbumsCount'], 3);
      expect(stats['aiTasksCount'], 5);
      expect(stats['totalPlaysCount'], 42);
      expect(stats['totalMinutesListened'], 185);

      final encoded = jsonEncode(data);
      expect(encoded, isNot(contains('Bob Private')));
      expect(encoded, isNot(contains('bob@cadence.ai')));
    });

    test('returns 404 when authenticated user record does not exist', () async {
      final token = signToken('usr_missing');
      final response = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/users/me'),
          headers: <String, String>{'authorization': 'Bearer $token'},
        ),
      );
      expect(response.statusCode, 404);
    });
  });

  group('PATCH /api/v1/users/me & GridFS avatar ownership', () {
    test(
      'updates permitted profile fields, genres, and owned GridFS avatar',
      () async {
        final token = signToken('usr_alice');
        final response = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/users/me'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'displayName': 'Alice Updated',
              'bio': 'Ambient producer & listener',
              'handle': '@Alice.New',
              'avatarMediaId': 'med_avatar_1',
              'favoriteGenres': <String>['Ambient', 'IDM', 'Lo-Fi'],
            }),
          ),
        );

        expect(response.statusCode, 200);
        final body = jsonDecode(await response.readAsString()) as Map;
        final data = body['data'] as Map<String, dynamic>;
        expect(data['displayName'], 'Alice Updated');
        expect(data['bio'], 'Ambient producer & listener');
        expect(data['handle'], 'alice.new');
        expect(data['avatarUrl'], '/api/v1/media/med_avatar_1/stream');
        expect(data['favoriteGenres'], <String>['Ambient', 'IDM', 'Lo-Fi']);
      },
    );

    test('uploads profile_avatar via POST /api/v1/media/upload and attaches it to profile', () async {
      final token = signToken('usr_alice');
      final uploadRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/media/upload'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'fileName': 'new_avatar.png',
            'mimeType': 'image/png',
            'purpose': 'profile_avatar',
            'dataBase64': base64Encode(<int>[
              137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82,
            ]),
          }),
        ),
      );
      expect(uploadRes.statusCode, 201);
      final uploadData =
          (jsonDecode(await uploadRes.readAsString()) as Map)['data']
              as Map<String, dynamic>;
      final uploadedId = uploadData['mediaId'] as String;
      expect(uploadedId, startsWith('med_'));

      final patchRes = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/users/me'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'avatarMediaId': uploadedId}),
        ),
      );
      expect(patchRes.statusCode, 200);
      final patchData =
          (jsonDecode(await patchRes.readAsString()) as Map)['data']
              as Map<String, dynamic>;
      expect(patchData['avatarUrl'], '/api/v1/media/$uploadedId/stream');
    });

    test('rejects non-image MIME on POST /api/v1/media/upload for profile_avatar with 400', () async {
      final token = signToken('usr_alice');
      final uploadRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/media/upload'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'fileName': 'not_image.mp3',
            'mimeType': 'audio/mpeg',
            'purpose': 'profile_avatar',
            'dataBase64': base64Encode(<int>[1, 2, 3, 4]),
          }),
        ),
      );
      expect(uploadRes.statusCode, 400);
    });

    test(
      'blocks cross-user GridFS avatar hijacking with 403 Forbidden',
      () async {
        final token = signToken('usr_alice');
        final response = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/users/me'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'avatarMediaId': 'med_bob_avatar',
            }),
          ),
        );
        expect(response.statusCode, 403);
      },
    );

    test(
      'returns 404 for unknown avatarMediaId and 400 for non-image media',
      () async {
        final token = signToken('usr_alice');

        final missing = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/users/me'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{'avatarMediaId': 'med_missing'}),
          ),
        );
        expect(missing.statusCode, 404);

        final wrongMime = await handler(
          Request(
            'PATCH',
            Uri.parse('http://localhost:8080/api/v1/users/me'),
            headers: <String, String>{
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(<String, Object?>{
              'avatarMediaId': 'med_alice_audio',
            }),
          ),
        );
        expect(wrongMime.statusCode, 400);
      },
    );

    test('rejects forbidden immutable fields with 400', () async {
      final token = signToken('usr_alice');
      final response = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/users/me'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'role': 'admin',
            'passwordHash': 'forged',
          }),
        ),
      );

      expect(response.statusCode, 400);
    });

    test('rejects invalid avatarUrl schemes and short displayName', () async {
      final token = signToken('usr_alice');

      final badName = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/users/me'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'displayName': 'A'}),
        ),
      );
      expect(badName.statusCode, 400);

      final badAvatar = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/users/me'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'avatarUrl': 'javascript:alert(1)',
          }),
        ),
      );
      expect(badAvatar.statusCode, 400);
    });
  });

  test(
    'MongoUserProfileRepository.deriveHandle normalizes email local parts',
    () {
      expect(
        MongoUserProfileRepository.deriveHandle(
          email: 'Elena+Studio@Example.com',
          displayName: 'Elena',
          userId: 'usr_123',
        ),
        'elena.studio',
      );
    },
  );
}
