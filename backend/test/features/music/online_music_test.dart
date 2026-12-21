import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

Handler _buildTestHandler(JamendoService jamendoService) {
  final env = EnvironmentConfig.fromMap(<String, String>{
    'APP_ENV': 'development',
    'JWT_SECRET': 'test_secret_key_at_least_32_characters_long_1234',
    'RATE_LIMITING_ENABLED': 'false',
  });
  final config = AppConfig.fromEnvironment(env);
  final mongo = MongoConnection.fromConfig(config);
  final healthController = HealthController(
    config: config,
    databaseHealthCheck: DatabaseHealthCheck(mongo),
  );
  final musicRoutes = MusicRoutes(
    controller: MusicController(jamendoService: jamendoService),
  );
  final router = ApiRouter(
    config: config,
    routeRegistry: RouteRegistry(
      healthRoutes: HealthRoutes(healthController),
      musicRouter: musicRoutes.router,
    ),
  );
  return router.buildHandler();
}

String _jamendoPayload(List<Map<String, Object?>> results) {
  return jsonEncode(<String, Object?>{
    'headers': <String, Object?>{
      'status': 'success',
      'code': 0,
      'error_message': '',
      'results_count': results.length,
    },
    'results': results,
  });
}

Map<String, Object?> _sampleJamendoTrack({
  String id = '123456',
  String name = 'Midnight Love',
  String artistName = 'Nova Echo',
  String audio = 'https://prod-1.storage.jamendo.com/?trackid=123456&format=mp32',
  List<String> genres = const <String>['electronic', 'pop'],
  bool downloadAllowed = true,
}) {
  return <String, Object?>{
    'id': id,
    'name': name,
    'duration': 214,
    'artist_id': '9001',
    'artist_name': artistName,
    'album_id': '5001',
    'album_name': 'Neon Horizons',
    'releasedate': '2025-05-10',
    'album_image': 'https://usercontent.jamendo.com?type=album&id=5001&width=400',
    'audio': audio,
    'audiodownload': downloadAllowed
        ? 'https://prod-1.storage.jamendo.com/download/track/123456/mp32/'
        : '',
    'audiodownload_allowed': downloadAllowed,
    'license_ccurl': 'http://creativecommons.org/licenses/by-nc-sa/3.0/',
    'shareurl': 'https://jamendo.com/track/123456',
    'musicinfo': <String, Object?>{
      'tags': <String, Object?>{'genres': genres},
    },
  };
}

void main() {
  group('JamendoEnvironment', () {
    test('loads client ID and validates configuration', () {
      final env = EnvironmentConfig.fromMap(<String, String>{
        'JAMENDO_CLIENT_ID': 'test_client_id_123',
        'JAMENDO_TIMEOUT_SECONDS': '15',
      });
      final jamendoEnv = JamendoEnvironment.fromEnvironment(env);

      expect(jamendoEnv.isConfigured, isTrue);
      expect(jamendoEnv.clientId, 'test_client_id_123');
      expect(jamendoEnv.apiBaseUrl, 'https://api.jamendo.com/v3.0');
      expect(jamendoEnv.timeoutSeconds, 15);
      expect(() => jamendoEnv.validate(), returnsNormally);
    });

    test('throws StateError when client ID is missing', () {
      final env = EnvironmentConfig.fromMap(const <String, String>{});
      final jamendoEnv = JamendoEnvironment.fromEnvironment(env);

      expect(jamendoEnv.isConfigured, isFalse);
      expect(() => jamendoEnv.validate(), throwsStateError);
    });
  });

  group('OnlineTrack model', () {
    test('parses Jamendo JSON and respects download permissions', () {
      final allowed = OnlineTrack.fromJamendoJson(
        _sampleJamendoTrack(downloadAllowed: true),
      );
      expect(allowed.id, '123456');
      expect(allowed.name, 'Midnight Love');
      expect(allowed.artistName, 'Nova Echo');
      expect(allowed.albumName, 'Neon Horizons');
      expect(allowed.genre, 'electronic');
      expect(allowed.genres, <String>['electronic', 'pop']);
      expect(allowed.audioDownloadAllowed, isTrue);
      expect(allowed.audioDownloadUrl, isNotNull);
      expect(allowed.isStreamable, isTrue);

      final restricted = OnlineTrack.fromJamendoJson(
        _sampleJamendoTrack(downloadAllowed: false),
      );
      expect(restricted.audioDownloadAllowed, isFalse);
      expect(restricted.audioDownloadUrl, isNull);
      expect(allowed.sourceTrackId, '123456');
      expect(allowed.licenseName, 'CC BY-NC-SA 3.0');
      expect(
        allowed.attributionText,
        '"Midnight Love" by Nova Echo — CC BY-NC-SA 3.0 — via Jamendo',
      );
      final json = allowed.toJson();
      expect(json['sourceTrackId'], '123456');
      expect(json['licenseName'], 'CC BY-NC-SA 3.0');
      expect(json['attributionText'], contains('CC BY-NC-SA 3.0'));
      final roundTrip = OnlineTrack.fromJson(Map<String, dynamic>.from(json));
      expect(roundTrip.licenseName, 'CC BY-NC-SA 3.0');
      expect(roundTrip.sourceTrackId, '123456');
    });

    test('normalizes missing/placeholder metadata, rejects unsafe URLs, and never fabricates licenses', () {
      final dirty = OnlineTrack.fromJamendoJson(<String, dynamic>{
        'id': '98765',
        'name': '  Solar\n\tPulse  ',
        'artist_name': 'null',
        'album_name': 'undefined',
        'releasedate': 'N/A',
        'album_image': 'javascript:alert(1)',
        'audio': 'https://prod-1.storage.jamendo.com/?trackid=98765&format=mp32',
        'duration': -5,
        'license_ccurl': 'javascript:evil()',
        'shareurl': 'data:text/html,<script>x</script>',
      });

      expect(dirty.id, '98765');
      expect(dirty.sourceTrackId, '98765');
      expect(dirty.name, 'Solar Pulse');
      expect(dirty.artistName, 'Unknown Artist');
      expect(dirty.albumName, isNull);
      expect(dirty.releaseDate, isNull);
      expect(dirty.albumImage, isNull);
      expect(dirty.durationSeconds, 0);
      expect(dirty.licenseUrl, isNull);
      expect(dirty.licenseName, isNull);
      expect(dirty.shareUrl, isNull);
      expect(dirty.attributionText, '"Solar Pulse" by Unknown Artist — via Jamendo');
    });
  });

  group('Online Music REST Endpoints', () {
    test('GET /api/v1/music/online/search returns matching tracks', () async {
      Uri? capturedUri;
      final service = JamendoService(
        environment: const JamendoEnvironment(clientId: 'secret_client_id'),
        fetcher: (uri) async {
          capturedUri = uri;
          return JamendoRawResponse(
            statusCode: 200,
            body: _jamendoPayload(<Map<String, Object?>>[
              _sampleJamendoTrack(id: '101', name: 'Love Signal'),
              // Non-streamable track should be filtered out.
              _sampleJamendoTrack(id: '102', name: 'Silent Track', audio: ''),
            ]),
          );
        },
      );
      final handler = _buildTestHandler(service);

      final response = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/search?q=love&limit=10&offset=5',
          ),
        ),
      );

      expect(response.statusCode, 200);
      expect(capturedUri?.queryParameters['client_id'], 'secret_client_id');
      expect(capturedUri?.queryParameters['search'], 'love');
      expect(capturedUri?.queryParameters['limit'], '10');
      expect(capturedUri?.queryParameters['offset'], '5');

      final body = jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['success'], isTrue);
      final data = body['data'] as Map<String, dynamic>;
      expect(data['provider'], 'jamendo');
      expect(data['query'], 'love');
      final tracks = data['tracks'] as List<dynamic>;
      expect(tracks, hasLength(1));
      expect((tracks.first as Map<String, dynamic>)['id'], '101');
      // Never leak client_id in response payload.
      expect(jsonEncode(body), isNot(contains('secret_client_id')));
    });

    test('GET /api/v1/music/online/search validates empty query', () async {
      final service = JamendoService(
        environment: const JamendoEnvironment(clientId: 'secret_client_id'),
      );
      final handler = _buildTestHandler(service);

      final response = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/music/online/search?q=   '),
        ),
      );

      expect(response.statusCode, 400);
      final body = jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      expect(body['success'], isFalse);
      expect((body['error'] as Map<String, dynamic>)['code'], 'invalid_query');
    });

    test('GET /api/v1/music/online/trending fetches popular tracks', () async {
      Uri? capturedUri;
      final service = JamendoService(
        environment: const JamendoEnvironment(clientId: 'secret_client_id'),
        fetcher: (uri) async {
          capturedUri = uri;
          return JamendoRawResponse(
            statusCode: 200,
            body: _jamendoPayload(<Map<String, Object?>>[
              _sampleJamendoTrack(id: '201', name: 'Trending Wave'),
            ]),
          );
        },
      );
      final handler = _buildTestHandler(service);

      final response = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/music/online/trending?limit=5'),
        ),
      );

      expect(response.statusCode, 200);
      expect(capturedUri?.queryParameters['order'], 'popularity_week');
      final body = jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      expect(data['sortBy'], 'popularity_week');
      expect((data['tracks'] as List<dynamic>), hasLength(1));
    });

    test('GET /api/v1/music/online/track/:id returns details, 400, and 404', () async {
      final service = JamendoService(
        environment: const JamendoEnvironment(clientId: 'secret_client_id'),
        fetcher: (uri) async {
          if (uri.queryParameters['id'] == '123456') {
            return JamendoRawResponse(
              statusCode: 200,
              body: _jamendoPayload(<Map<String, Object?>>[
                _sampleJamendoTrack(id: '123456'),
              ]),
            );
          }
          return JamendoRawResponse(
            statusCode: 200,
            body: _jamendoPayload(const <Map<String, Object?>>[]),
          );
        },
      );
      final handler = _buildTestHandler(service);

      final okRes = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/track/123456')),
      );
      expect(okRes.statusCode, 200);
      final okBody = jsonDecode(await okRes.readAsString()) as Map<String, dynamic>;
      expect(((okBody['data'] as Map)['track'] as Map)['id'], '123456');

      final notFoundRes = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/track/999999999')),
      );
      expect(notFoundRes.statusCode, 404);

      final badIdRes = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/track/not-a-number')),
      );
      expect(badIdRes.statusCode, 400);
    });

    test('GET /api/v1/music/online/genres lists real genres and filters by genre', () async {
      final requestedUris = <Uri>[];
      final service = JamendoService(
        environment: const JamendoEnvironment(clientId: 'secret_client_id'),
        fetcher: (uri) async {
          requestedUris.add(uri);
          if (uri.queryParameters['tags'] == 'rock') {
            return JamendoRawResponse(
              statusCode: 200,
              body: _jamendoPayload(<Map<String, Object?>>[
                _sampleJamendoTrack(
                  id: '301',
                  name: 'Electric Guitar Sky',
                  genres: const <String>['rock'],
                ),
              ]),
            );
          }
          return JamendoRawResponse(
            statusCode: 200,
            body: _jamendoPayload(<Map<String, Object?>>[
              _sampleJamendoTrack(id: '401', genres: const <String>['rock', 'indie']),
              _sampleJamendoTrack(id: '402', genres: const <String>['rock']),
            ]),
          );
        },
      );
      final handler = _buildTestHandler(service);

      final genresRes = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/genres')),
      );
      expect(genresRes.statusCode, 200);
      final genresBody =
          jsonDecode(await genresRes.readAsString()) as Map<String, dynamic>;
      final genres = (genresBody['data'] as Map)['genres'] as List<dynamic>;
      expect(genres, hasLength(2));
      expect((genres.first as Map)['id'], 'rock');
      expect((genres.first as Map)['trackCount'], 2);

      final byGenreRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/music/online/genres?genre=rock&limit=5'),
        ),
      );
      expect(byGenreRes.statusCode, 200);
      final byGenreBody =
          jsonDecode(await byGenreRes.readAsString()) as Map<String, dynamic>;
      final byGenreData = byGenreBody['data'] as Map<String, dynamic>;
      expect(byGenreData['selectedGenre'], 'rock');
      expect((byGenreData['tracks'] as List<dynamic>), hasLength(1));
    });

    test('handles upstream timeouts and network errors safely', () async {
      final timeoutService = JamendoService(
        environment: const JamendoEnvironment(clientId: 'secret_client_id'),
        fetcher: (_) => Future<JamendoRawResponse>.error(
          TimeoutException('Upstream timed out'),
        ),
      );
      final timeoutHandler = _buildTestHandler(timeoutService);
      final timeoutRes = await timeoutHandler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/trending')),
      );
      expect(timeoutRes.statusCode, 503);
      final timeoutBody = await timeoutRes.readAsString();
      expect(timeoutBody, isNot(contains('secret_client_id')));

      final socketService = JamendoService(
        environment: const JamendoEnvironment(clientId: 'secret_client_id'),
        fetcher: (_) => Future<JamendoRawResponse>.error(
          const SocketException('Network unreachable'),
        ),
      );
      final socketHandler = _buildTestHandler(socketService);
      final socketRes = await socketHandler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/trending')),
      );
      expect(socketRes.statusCode, 503);
    });

    test('filters out unrelated Jamendo OR-tokenization results for gibberish queries', () async {
      final service = JamendoService(
        environment: const JamendoEnvironment(clientId: 'secret_client_id'),
        fetcher: (_) async => JamendoRawResponse(
          statusCode: 200,
          body: _jamendoPayload(<Map<String, Object?>>[
            _sampleJamendoTrack(
              id: '901',
              name: 'VDenV999 - Brainwashing',
              artistName: 'VDenV999',
            ),
            _sampleJamendoTrack(
              id: '902',
              name: '999',
              artistName: 'iib Karadesh',
            ),
          ]),
        ),
      );
      final handler = _buildTestHandler(service);

      final response = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/search?q=zzzznonexistenttrackxyz999&limit=2',
          ),
        ),
      );
      expect(response.statusCode, 200);
      final data =
          (jsonDecode(await response.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(data['tracks'], isEmpty);
      final pagination = data['pagination'] as Map<String, dynamic>;
      expect(pagination['count'], 0);
      expect(pagination['hasMore'], isFalse);
    });

    test('supports title, artist, and album field-specific searches and rejects invalid field', () async {
      final uris = <Uri>[];
      final service = JamendoService(
        environment: const JamendoEnvironment(clientId: 'secret_client_id'),
        fetcher: (uri) async {
          uris.add(uri);
          return JamendoRawResponse(
            statusCode: 200,
            body: _jamendoPayload(<Map<String, Object?>>[
              _sampleJamendoTrack(
                id: '501',
                name: 'Midnight Love',
                artistName: 'Nova Echo',
              ),
            ]),
          );
        },
      );
      final handler = _buildTestHandler(service);

      final titleRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/search?q=Midnight+Love&field=title',
          ),
        ),
      );
      expect(titleRes.statusCode, 200);
      expect(uris.last.queryParameters['namesearch'], 'Midnight Love');

      final artistRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/search?q=Nova+Echo&field=artist',
          ),
        ),
      );
      expect(artistRes.statusCode, 200);
      expect(uris.last.queryParameters['artist_name'], 'Nova Echo');

      final albumRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/search?q=Neon+Horizons&field=album',
          ),
        ),
      );
      expect(albumRes.statusCode, 200);
      expect(uris.last.queryParameters['album_name'], 'Neon Horizons');

      final invalidFieldRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/search?q=love&field=unknown',
          ),
        ),
      );
      expect(invalidFieldRes.statusCode, 400);
    });

    test('normalizes whitespace/case, caches identical searches, separates pagination/queries, and never caches failures', () async {
      var upstreamCalls = 0;
      var failNext = false;
      final service = JamendoService(
        environment: const JamendoEnvironment(clientId: 'secret_client_id'),
        fetcher: (uri) async {
          upstreamCalls++;
          if (failNext) {
            throw TimeoutException('temporary upstream timeout');
          }
          final q = (uri.queryParameters['search'] ?? '').toLowerCase();
          if (q.contains('nova')) {
            return JamendoRawResponse(
              statusCode: 200,
              body: _jamendoPayload(<Map<String, Object?>>[
                _sampleJamendoTrack(id: '601', artistName: 'Nova Echo'),
              ]),
            );
          }
          return JamendoRawResponse(
            statusCode: 200,
            body: _jamendoPayload(<Map<String, Object?>>[
              _sampleJamendoTrack(id: '602', name: 'Midnight Love'),
            ]),
          );
        },
      );

      // 1. Whitespace + case normalization share the exact same cache entry.
      final p1 = await service.searchTracks(query: '  MIDNIGHT   Love  ', limit: 10, offset: 0);
      expect(p1.tracks, hasLength(1));
      expect(upstreamCalls, 1);

      final p1Cached = await service.searchTracks(query: 'midnight love', limit: 10, offset: 0);
      expect(p1Cached.tracks.first.id, '602');
      expect(upstreamCalls, 1);

      // 2. Different query does not collide.
      final p2 = await service.searchTracks(query: 'Nova Echo', limit: 10, offset: 0);
      expect(p2.tracks.first.id, '601');
      expect(upstreamCalls, 2);

      // 3. Different pagination (offset/limit) does not collide.
      await service.searchTracks(query: 'midnight love', limit: 10, offset: 10);
      expect(upstreamCalls, 3);

      // 4. Failed upstream call is NOT cached as empty; subsequent retry succeeds.
      failNext = true;
      await expectLater(
        service.searchTracks(query: 'Midnight', limit: 5, offset: 0),
        throwsA(isA<ServiceUnavailableException>()),
      );
      final callsAfterFailure = upstreamCalls;
      failNext = false;
      final recovered = await service.searchTracks(query: 'Midnight', limit: 5, offset: 0);
      expect(recovered.tracks, hasLength(1));
      expect(upstreamCalls, callsAfterFailure + 1);
    });

    test('reuses owned HttpClient across requests and closes cleanly on shutdown', () async {
      var requestCount = 0;
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((HttpRequest req) async {
        requestCount++;
        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType.json;
        req.response.write(
          _jamendoPayload(<Map<String, Object?>>[
            _sampleJamendoTrack(id: '70$requestCount', name: 'Loopback Signal'),
          ]),
        );
        await req.response.close();
      });

      final service = JamendoService(
        environment: JamendoEnvironment(
          clientId: 'secret_client_id',
          apiBaseUrl: 'http://127.0.0.1:${server.port}',
        ),
        cacheTtl: Duration.zero,
        searchCacheTtl: Duration.zero,
      );

      try {
        final r1 = await service.searchTracks(query: 'Loopback');
        final r2 = await service.searchTracks(query: 'Signal');
        expect(r1.tracks, hasLength(1));
        expect(r2.tracks, hasLength(1));
        expect(requestCount, 2);
      } finally {
        service.close(force: true);
        await server.close(force: true);
      }
    });
  });
}
