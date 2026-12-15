import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryDownloadsRepository implements DownloadsRepository {
  _InMemoryDownloadsRepository(this._tracks);

  final Map<String, DownloadableTrackCandidate> _tracks;
  final Map<String, DownloadRecordModel> _records =
      <String, DownloadRecordModel>{};

  String _key(String userId, String trackId) => '$userId::$trackId';

  @override
  Future<List<DownloadRecordModel>> listUserDownloads(String userId) async {
    final items = _records.values
        .where((record) => record.userId == userId)
        .toList();
    items.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return items;
  }

  @override
  Future<DownloadRecordModel?> findUserDownload({
    required String userId,
    required String trackId,
  }) async {
    return _records[_key(userId, trackId)];
  }

  @override
  Future<DownloadableTrackCandidate?> findTrackCandidate(String trackId) async {
    return _tracks[trackId];
  }

  @override
  Future<List<DownloadableTrackCandidate>> listDownloadableCatalog({
    int limit = 25,
  }) async {
    return _tracks.values
        .where((track) => track.canDownloadOffline)
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<DownloadRecordModel> upsertDownload(DownloadRecordModel record) async {
    _records[_key(record.userId, record.trackId)] = record;
    return record;
  }

  @override
  Future<bool> deleteDownload({
    required String userId,
    required String trackId,
  }) async {
    return _records.remove(_key(userId, trackId)) != null;
  }

  @override
  Future<int> clearUserDownloads(String userId) async {
    final keysToRemove = _records.entries
        .where((entry) => entry.value.userId == userId)
        .map((entry) => entry.key)
        .toList(growable: false);
    for (final key in keysToRemove) {
      _records.remove(key);
    }
    return keysToRemove.length;
  }
}

class _StubSessionRepository implements SessionRepository {
  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async => null;

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => null;
}

void main() {
  const testSecret = 'test-signing-secret-downloads-module-only';
  late Handler handler;
  late _InMemoryDownloadsRepository repo;

  String signToken(String userId) {
    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': 'ses_dl_01',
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

    repo = _InMemoryDownloadsRepository(<String, DownloadableTrackCandidate>{
      'trk_licensed_01': const DownloadableTrackCandidate(
        trackId: 'trk_licensed_01',
        title: 'Midnight Echoes',
        artistId: 'art_01',
        artistName: 'Kaelen Vance',
        albumId: 'alb_01',
        albumTitle: 'Velvet Horizon',
        audioUrl: '/api/v1/media/med_01/stream',
        artworkUrl: 'https://cdn.example.com/art1.jpg',
        durationSeconds: 218,
        isDownloadable: true,
      ),
      'trk_stem_02': const DownloadableTrackCandidate(
        trackId: 'trk_stem_02',
        title: 'Nocturne Vocals Stem',
        artistId: 'art_02',
        artistName: 'Cadence Studio',
        audioUrl: '/api/v1/media/med_02/stream',
        durationSeconds: 185,
        isDownloadable: true,
        isAiSynthesized: true,
      ),
      'trk_restricted_03': const DownloadableTrackCandidate(
        trackId: 'trk_restricted_03',
        title: 'Stream Only Exclusive',
        artistId: 'art_03',
        artistName: 'Restricted Label',
        audioUrl: '/api/v1/media/med_03/stream',
        durationSeconds: 192,
        isDownloadable: false,
      ),
    });

    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: _StubSessionRepository(),
    );
    final downloadsRoutes = DownloadsRoutes(
      sessionService: authSessionService,
      controller: DownloadsController(DownloadsService(repo)),
    );
    final registry = RouteRegistry(
      healthRoutes: HealthRoutes(HealthController(config: config)),
      downloadsRouter: downloadsRoutes.router,
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: registry,
      logSink: (_) {},
    ).buildHandler();
  });

  group('/api/v1/downloads', () {
    test('rejects unauthenticated requests with 401', () async {
      final response = await handler(
        Request('GET', Uri.parse('http://localhost:8080/api/v1/downloads')),
      );
      expect(response.statusCode, 401);
    });

    test('enforces FR-DL-01 licensing eligibility and returns 403 for restricted tracks', () async {
      final token = signToken('usr_01');
      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/downloads'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_restricted_03',
            'quality': 'lossless',
          }),
        ),
      );

      expect(response.statusCode, 403);
      final decoded =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      final error = decoded['error'] as Map<String, dynamic>;
      expect(error['code'], 'download_not_permitted');
    });

    test('returns 404 when registering unknown track', () async {
      final token = signToken('usr_01');
      final response = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/downloads'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'trackId': 'trk_missing'}),
        ),
      );
      expect(response.statusCode, 404);
    });

    test('registers, updates status/size, filters, isolates by owner, and removes downloads', () async {
      final tokenA = signToken('usr_a');
      final tokenB = signToken('usr_b');

      // User A registers licensed track.
      final createRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/downloads'),
          headers: <String, String>{
            'authorization': 'Bearer $tokenA',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_licensed_01',
            'quality': 'lossless',
            'category': 'track',
          }),
        ),
      );
      expect(createRes.statusCode, 201);
      final created =
          (jsonDecode(await createRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(created['trackId'], 'trk_licensed_01');
      expect(created['downloadUrl'], '/api/v1/media/med_01/stream');
      expect(created['status'], 'queued');

      // User A syncs completion and real byte size.
      final patchRes = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/downloads/trk_licensed_01'),
          headers: <String, String>{
            'authorization': 'Bearer $tokenA',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'status': 'completed',
            'sizeBytes': 12582912,
          }),
        ),
      );
      expect(patchRes.statusCode, 200);
      final patched =
          (jsonDecode(await patchRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(patched['status'], 'completed');
      expect(patched['sizeBytes'], 12582912);
      expect(patched['isCompleted'], isTrue);

      // User B cannot update User A's download record.
      final crossUserPatch = await handler(
        Request(
          'PATCH',
          Uri.parse('http://localhost:8080/api/v1/downloads/trk_licensed_01'),
          headers: <String, String>{
            'authorization': 'Bearer $tokenB',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'status': 'cancelled'}),
        ),
      );
      expect(crossUserPatch.statusCode, 404);

      // User A registers a stem too.
      final stemRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/downloads'),
          headers: <String, String>{
            'authorization': 'Bearer $tokenA',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_stem_02',
            'quality': 'hires',
            'category': 'stem',
          }),
        ),
      );
      expect(stemRes.statusCode, 201);

      // List User A downloads filtered by category=stem.
      final listStemRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/downloads?category=stem'),
          headers: <String, String>{'authorization': 'Bearer $tokenA'},
        ),
      );
      expect(listStemRes.statusCode, 200);
      final stemData =
          (jsonDecode(await listStemRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      final stemItems = stemData['items'] as List<dynamic>;
      expect(stemItems.length, 1);
      expect(
        (stemItems.first as Map<String, dynamic>)['trackId'],
        'trk_stem_02',
      );

      // User B sees 0 items and 2 available downloadable tracks (excluding restricted).
      final listUserBRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/downloads'),
          headers: <String, String>{'authorization': 'Bearer $tokenB'},
        ),
      );
      expect(listUserBRes.statusCode, 200);
      final userBData =
          (jsonDecode(await listUserBRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect((userBData['items'] as List<dynamic>), isEmpty);
      final availableB = userBData['availableTracks'] as List<dynamic>;
      expect(availableB.length, 2);

      // User A deletes one download.
      final deleteOneRes = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/downloads/trk_licensed_01'),
          headers: <String, String>{'authorization': 'Bearer $tokenA'},
        ),
      );
      expect(deleteOneRes.statusCode, 200);
      final deleteOneData =
          (jsonDecode(await deleteOneRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(deleteOneData['removed'], isTrue);

      // User A clears remaining downloads.
      final clearRes = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/downloads'),
          headers: <String, String>{'authorization': 'Bearer $tokenA'},
        ),
      );
      expect(clearRes.statusCode, 200);
      final clearData =
          (jsonDecode(await clearRes.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(clearData['removedCount'], 1);
    });

    test('validates query and body fields with 400', () async {
      final token = signToken('usr_01');
      final badQuery = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/downloads?sort=invalid'),
          headers: <String, String>{'authorization': 'Bearer $token'},
        ),
      );
      expect(badQuery.statusCode, 400);

      final badBody = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/downloads'),
          headers: <String, String>{
            'authorization': 'Bearer $token',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'trackId': 'trk_licensed_01',
            'quality': 'ultra_fake',
          }),
        ),
      );
      expect(badBody.statusCode, 400);
    });
  });
}
