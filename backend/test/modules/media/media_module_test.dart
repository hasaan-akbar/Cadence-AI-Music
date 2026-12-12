import 'dart:convert';
import 'dart:typed_data';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryMediaAndPlaylistsStore
    implements MediaRepository, PlaylistsRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, MediaRecord> mediaRecords = <String, MediaRecord>{};
  final Map<String, Uint8List> mediaBytes = <String, Uint8List>{};
  final Map<String, PlaylistRecord> playlists = <String, PlaylistRecord>{};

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
      gridFsFileId: 'gridfs_$mediaId',
      ownerId: ownerId,
      fileName: fileName,
      mimeType: mimeType,
      sizeBytes: bytes.length,
      purpose: purpose,
      createdAt: createdAt,
    );
    mediaRecords[mediaId] = record;
    mediaBytes[mediaId] = Uint8List.fromList(bytes);
    return record;
  }

  @override
  Future<MediaRecord?> findMediaById(String mediaId) async =>
      mediaRecords[mediaId];

  @override
  Future<MediaStreamPayload?> readMediaStream(String mediaId) async {
    final record = mediaRecords[mediaId];
    final bytes = mediaBytes[mediaId];
    if (record == null || bytes == null) return null;
    return MediaStreamPayload(record: record, bytes: bytes);
  }

  @override
  Future<List<PlaylistRecord>> fetchAccessiblePlaylists({
    String? userId,
  }) async {
    return playlists.values
        .where(
          (p) =>
              p.isPublic ||
              (userId != null && userId.isNotEmpty && p.ownerId == userId),
        )
        .toList(growable: false);
  }

  @override
  Future<PlaylistRecord?> findPlaylistById(String playlistId) async =>
      playlists[playlistId];

  @override
  Future<PlaylistRecord> createPlaylist(PlaylistRecord record) async {
    playlists[record.playlistId] = record;
    return record;
  }

  @override
  Future<PlaylistRecord> updatePlaylist(PlaylistRecord record) async {
    playlists[record.playlistId] = record;
    return record;
  }

  @override
  Future<bool> deletePlaylist({
    required String playlistId,
    required String ownerId,
  }) async {
    final existing = playlists[playlistId];
    if (existing == null || existing.ownerId != ownerId) return false;
    playlists.remove(playlistId);
    return true;
  }

  @override
  Future<List<CatalogTrackRecord>> findTracksByIds(
    List<String> trackIds,
  ) async => const <CatalogTrackRecord>[];

  @override
  Future<CatalogTrackRecord?> findTrackById(String trackId) async => null;

  @override
  Future<Set<String>> findLikedTrackIds({
    required String userId,
    required List<String> trackIds,
  }) async => const <String>{};

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-media-and-create-playlist';
  // Minimal valid 1x1 PNG bytes.
  final samplePngBytes = Uint8List.fromList(<int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG header
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, // IHDR
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
    0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
    0x42, 0x60, 0x82,
  ]);

  late _InMemoryMediaAndPlaylistsStore store;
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
    );

    store = _InMemoryMediaAndPlaylistsStore();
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

    final jwtService = JwtTokenService(security);
    userAToken = jwtService.issueAccessToken(
      userId: 'usr_a',
      sessionId: 'ses_a',
      role: 'listener',
    );
    userBToken = jwtService.issueAccessToken(
      userId: 'usr_b',
      sessionId: 'ses_b',
      role: 'listener',
    );

    final sessionService = AuthSessionService(
      tokenService: jwtService,
      sessionRepository: store,
    );
    final mediaService = MediaService(store);
    final mediaRoutes = MediaRoutes(
      sessionService: sessionService,
      controller: MediaController(service: mediaService),
    );
    final playlistsService = PlaylistsService(store, mediaRepository: store);
    final playlistsRoutes = PlaylistsRoutes(
      sessionService: sessionService,
      controller: PlaylistsController(
        service: playlistsService,
        sessionService: sessionService,
      ),
    );

    final mongoConn = MongoConnection.fromConfig(config);
    final healthRoutes = HealthRoutes(
      HealthController(
        config: config,
        databaseHealthCheck: DatabaseHealthCheck(mongoConn),
      ),
    );
    final registry = RouteRegistry(
      healthRoutes: healthRoutes,
      playlistsRouter: playlistsRoutes.router,
      mediaRouter: mediaRoutes.router,
    );
    handler = ApiRouter(config: config, routeRegistry: registry).buildHandler();
  });

  Future<Response> send(
    String method,
    String path, {
    String? bearerToken,
    Map<String, Object?>? body,
  }) {
    final headers = <String, String>{
      if (bearerToken != null) 'authorization': 'Bearer $bearerToken',
      if (body != null) 'content-type': 'application/json',
    };
    return Future<Response>.sync(
      () => handler(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: headers,
          body: body == null ? null : jsonEncode(body),
        ),
      ),
    );
  }

  group('GridFS Media Upload & Stream (/api/v1/media)', () {
    test('uploads PNG cover (201) and streams exact bytes (200)', () async {
      final uploadResp = await send(
        'POST',
        '/api/v1/media/upload',
        bearerToken: userAToken,
        body: <String, Object?>{
          'fileName': 'midnight_cover.png',
          'mimeType': 'image/png',
          'purpose': 'playlist_cover',
          'dataBase64': base64Encode(samplePngBytes),
        },
      );
      expect(uploadResp.statusCode, 201);
      final data =
          (jsonDecode(await uploadResp.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      final mediaId = data['mediaId'] as String;
      expect(mediaId, startsWith('med_'));
      expect(data['url'], '/api/v1/media/$mediaId/stream');
      expect(data['mimeType'], 'image/png');
      expect(data['sizeBytes'], samplePngBytes.length);

      final streamResp = await send('GET', '/api/v1/media/$mediaId/stream');
      expect(streamResp.statusCode, 200);
      expect(streamResp.headers['content-type'], 'image/png');
      final streamed = await streamResp.read().expand((c) => c).toList();
      expect(streamed, orderedEquals(samplePngBytes));

      final missingResp = await send('GET', '/api/v1/media/med_missing/stream');
      expect(missingResp.statusCode, 404);
    });

    test(
      'rejects unauthenticated upload (401) and invalid MIME/base64 (400)',
      () async {
        final guestResp = await send(
          'POST',
          '/api/v1/media/upload',
          body: <String, Object?>{
            'fileName': 'cover.png',
            'mimeType': 'image/png',
            'dataBase64': base64Encode(samplePngBytes),
          },
        );
        expect(guestResp.statusCode, 401);

        final wrongMime = await send(
          'POST',
          '/api/v1/media/upload',
          bearerToken: userAToken,
          body: <String, Object?>{
            'fileName': 'song.mp3',
            'mimeType': 'audio/mpeg',
            'purpose': 'playlist_cover',
            'dataBase64': base64Encode(samplePngBytes),
          },
        );
        expect(wrongMime.statusCode, 400);

        final badBase64 = await send(
          'POST',
          '/api/v1/media/upload',
          bearerToken: userAToken,
          body: <String, Object?>{
            'fileName': 'cover.png',
            'mimeType': 'image/png',
            'purpose': 'playlist_cover',
            'dataBase64': '%%%not-base64%%%',
          },
        );
        expect(badBase64.statusCode, 400);
      },
    );
  });

  group('POST /api/v1/playlists — GridFS cover & artworkRef validation', () {
    test('links owned GridFS cover mediaId and rejects non-owner or missing mediaId', () async {
      final uploadResp = await send(
        'POST',
        '/api/v1/media/upload',
        bearerToken: userAToken,
        body: <String, Object?>{
          'fileName': 'synth_cover.png',
          'mimeType': 'image/png',
          'purpose': 'playlist_cover',
          'dataBase64': base64Encode(samplePngBytes),
        },
      );
      final mediaId =
          ((jsonDecode(await uploadResp.readAsString())
                      as Map<String, dynamic>)['data']
                  as Map<String, dynamic>)['mediaId']
              as String;

      // User B cannot attach User A's uploaded mediaId -> 403.
      final stolenResp = await send(
        'POST',
        '/api/v1/playlists',
        bearerToken: userBToken,
        body: <String, Object?>{
          'name': 'Bob Steal Attempt',
          'artworkMediaId': mediaId,
        },
      );
      expect(stolenResp.statusCode, 403);

      // Missing mediaId -> 404.
      final missingMediaResp = await send(
        'POST',
        '/api/v1/playlists',
        bearerToken: userAToken,
        body: <String, Object?>{
          'name': 'Missing Cover Ref',
          'artworkMediaId': 'med_nonexistent',
        },
      );
      expect(missingMediaResp.statusCode, 404);

      // User A attaches own mediaId -> 201 with canonical stream artworkRef.
      final createdResp = await send(
        'POST',
        '/api/v1/playlists',
        bearerToken: userAToken,
        body: <String, Object?>{
          'name': 'GridFS Nocturne',
          'description': 'Custom uploaded cover stored in GridFS.',
          'visibility': 'private',
          'artworkMediaId': mediaId,
        },
      );
      expect(createdResp.statusCode, 201);
      final playlist =
          (jsonDecode(await createdResp.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(playlist['artworkMediaId'], mediaId);
      expect(playlist['artworkUrl'], '/api/v1/media/$mediaId/stream');
      expect(playlist['artworkRef'], '/api/v1/media/$mediaId/stream');
    });

    test(
      'accepts preset cover refs and rejects unsafe artworkUrl schemes',
      () async {
        final badUrlResp = await send(
          'POST',
          '/api/v1/playlists',
          bearerToken: userAToken,
          body: <String, Object?>{
            'name': 'Bad Scheme',
            'artworkUrl': 'javascript:alert(1)',
          },
        );
        expect(badUrlResp.statusCode, 400);

        final presetResp = await send(
          'POST',
          '/api/v1/playlists',
          bearerToken: userAToken,
          body: <String, Object?>{
            'name': 'Ultraviolet Session',
            'visibility': 'public',
            'artworkUrl': 'preset:ultraviolet',
          },
        );
        expect(presetResp.statusCode, 201);
        final data =
            (jsonDecode(await presetResp.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(data['artworkRef'], 'preset:ultraviolet');
        expect(data['visibility'], 'public');
      },
    );
  });
}
