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
  });
}
