import 'dart:typed_data';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _ChunkedMemoryMediaRepo
    implements ChunkedMediaRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, MediaRecord> records = <String, MediaRecord>{};
  final Map<String, Uint8List> payloads = <String, Uint8List>{};
  int openStreamCalls = 0;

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
    records[mediaId] = record;
    payloads[mediaId] = Uint8List.fromList(bytes);
    return record;
  }

  @override
  Future<MediaRecord?> findMediaById(String mediaId) async => records[mediaId];

  @override
  Future<MediaStreamPayload?> readMediaStream(String mediaId) async {
    final record = records[mediaId];
    final bytes = payloads[mediaId];
    if (record == null || bytes == null) return null;
    return MediaStreamPayload(record: record, bytes: bytes);
  }

  @override
  Future<MediaChunkedStream?> openMediaStream(
    String mediaId, {
    MediaByteRange? range,
  }) async {
    openStreamCalls++;
    final record = records[mediaId];
    final bytes = payloads[mediaId];
    if (record == null || bytes == null) return null;

    const chunkSize =
        64 * 1024; // 64 KiB chunks to verify multi-chunk streaming
    final start = range?.start ?? 0;
    final end = range?.end ?? (bytes.length - 1);

    Stream<List<int>> emitChunks() async* {
      var cursor = start;
      while (cursor <= end) {
        final nextEnd = (cursor + chunkSize - 1) > end
            ? end
            : (cursor + chunkSize - 1);
        yield Uint8List.sublistView(bytes, cursor, nextEnd + 1);
        cursor = nextEnd + 1;
      }
    }

    return MediaChunkedStream(
      record: record,
      stream: emitChunks(),
      totalLength: bytes.length,
      range: range,
    );
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const secret = 'phase84_media_streaming_test_secret_at_least_32_chars';
  late _ChunkedMemoryMediaRepo repo;
  late Handler handler;
  late String ownerToken;
  late String otherToken;

  setUp(() async {
    const security = SecurityConfig(
      jwtSecret: secret,
      accessTokenExpiry: '15m',
      refreshTokenExpiry: '30d',
      corsAllowedOrigins: <String>['*'],
    );
    const config = AppConfig(
      environment: 'test',
      host: '127.0.0.1',
      port: 8080,
      mongodbUri: 'mongodb://127.0.0.1:27017',
      mongodbDatabase: 'cadence_music',
      gridFsBucketName: 'cadence_media',
      security: security,
      email: EmailConfig(
        host: '',
        port: 587,
        username: '',
        password: '',
        fromAddress: '',
      ),
    );
    repo = _ChunkedMemoryMediaRepo();
    repo.users['usr_owner'] = const AuthUserRecord(
      userId: 'usr_owner',
      email: 'owner@cadence.test',
      displayName: 'Owner',
      role: 'listener',
      accountStatus: 'active',
    );
    repo.users['usr_other'] = const AuthUserRecord(
      userId: 'usr_other',
      email: 'other@cadence.test',
      displayName: 'Other',
      role: 'listener',
      accountStatus: 'active',
    );
    repo.sessions['ses_owner'] = AuthSessionRecord(
      sessionId: 'ses_owner',
      userId: 'usr_owner',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(days: 1)),
    );
    repo.sessions['ses_other'] = AuthSessionRecord(
      sessionId: 'ses_other',
      userId: 'usr_other',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(days: 1)),
    );

    final jwt = JwtTokenService(security);
    ownerToken = jwt.issueAccessToken(
      userId: 'usr_owner',
      sessionId: 'ses_owner',
      role: 'listener',
    );
    otherToken = jwt.issueAccessToken(
      userId: 'usr_other',
      sessionId: 'ses_other',
      role: 'listener',
    );

    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: repo,
      verifyActiveSession: true,
    );
    final mediaService = MediaService(repo);
    final mediaRoutes = MediaRoutes(
      sessionService: sessionService,
      controller: MediaController(
        service: mediaService,
        sessionService: sessionService,
      ),
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        mediaRouter: mediaRoutes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  group('Phase 8.4: GridFS chunked streaming, HTTP Range & ETag caching', () {
    test('supports full 200 streaming and 206 Partial Content Range requests on large multi-chunk audio', () async {
      // 1 MiB synthetic audio buffer (spans 16 x 64 KiB chunks)
      final largeAudio = Uint8List.fromList(
        List<int>.generate(1024 * 1024, (i) => i % 251),
      );
      await repo.storeMedia(
        mediaId: 'med_large_audio_01',
        ownerId: 'usr_owner',
        fileName: 'studio_mix.mp3',
        mimeType: 'audio/mpeg',
        purpose: 'audio_track',
        bytes: largeAudio,
        createdAt: DateTime.utc(2026, 12, 24),
      );

      // 1. Unauthorized request must fail BEFORE opening any GridFS chunk stream.
      final unauth = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/media/med_large_audio_01/stream',
          ),
        ),
      );
      expect(unauth.statusCode, 401);
      expect(repo.openStreamCalls, 0);

      // 2. Non-owner request must fail with 403 BEFORE opening any GridFS chunk stream.
      final forbidden = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/media/med_large_audio_01/stream',
          ),
          headers: <String, String>{'authorization': 'Bearer $otherToken'},
        ),
      );
      expect(forbidden.statusCode, 403);
      expect(repo.openStreamCalls, 0);

      // 3. Partial Range request across chunk boundaries -> 206 Partial Content.
      final rangeResp = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/media/med_large_audio_01/stream',
          ),
          headers: <String, String>{
            'authorization': 'Bearer $ownerToken',
            'range': 'bytes=65000-131500',
          },
        ),
      );
      expect(rangeResp.statusCode, 206);
      expect(rangeResp.headers['accept-ranges'], 'bytes');
      expect(rangeResp.headers['content-type'], 'audio/mpeg');
      expect(rangeResp.headers['content-range'], 'bytes 65000-131500/1048576');
      expect(rangeResp.headers['content-length'], '${131500 - 65000 + 1}');
      expect(rangeResp.headers['cache-control'], 'private, no-store');

      final rangeBytes = await rangeResp.read().fold<List<int>>(
        <int>[],
        (acc, chunk) => acc..addAll(chunk),
      );
      expect(rangeBytes, largeAudio.sublist(65000, 131501));

      // 4. Unsatisfiable Range -> 416 Range Not Satisfiable.
      final invalidRange = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/media/med_large_audio_01/stream',
          ),
          headers: <String, String>{
            'authorization': 'Bearer $ownerToken',
            'range': 'bytes=2000000-2000100',
          },
        ),
      );
      expect(invalidRange.statusCode, 416);
      expect(invalidRange.headers['content-range'], 'bytes */1048576');
    });

    test('supports ETag / If-None-Match 304 caching for public artwork without re-reading chunks', () async {
      final pngBytes = Uint8List.fromList(<int>[
        0x89,
        0x50,
        0x4E,
        0x47,
        1,
        2,
        3,
        4,
      ]);
      await repo.storeMedia(
        mediaId: 'med_cover_01',
        ownerId: 'usr_owner',
        fileName: 'cover.png',
        mimeType: 'image/png',
        purpose: 'playlist_cover',
        bytes: pngBytes,
        createdAt: DateTime.utc(2026, 12, 24),
      );

      final first = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/media/med_cover_01/stream'),
        ),
      );
      expect(first.statusCode, 200);
      final etag = first.headers['etag'];
      expect(etag, isNotNull);
      expect(first.headers['cache-control'], 'public, max-age=3600');
      expect(repo.openStreamCalls, 1);

      final cached = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/media/med_cover_01/stream'),
          headers: <String, String>{'if-none-match': etag!},
        ),
      );
      expect(cached.statusCode, 304);
      expect(repo.openStreamCalls, 1);
    });
  });
}
