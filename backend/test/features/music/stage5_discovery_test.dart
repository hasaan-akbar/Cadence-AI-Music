import 'dart:convert';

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

Map<String, Object?> _track({
  required String id,
  required String name,
  String artistId = '9001',
  String artistName = 'Luna Park',
  String albumId = '5001',
  String albumName = 'Nocturne',
  List<String> genres = const <String>['ambient'],
}) {
  return <String, Object?>{
    'id': id,
    'name': name,
    'duration': 210,
    'artist_id': artistId,
    'artist_name': artistName,
    'album_id': albumId,
    'album_name': albumName,
    'album_image': 'https://usercontent.jamendo.com?type=album&id=$albumId',
    'audio': 'https://prod-1.storage.jamendo.com/?trackid=$id&format=mp32',
    'audiodownload_allowed': false,
    'releasedate': '2024-05-10',
    'license_ccurl': 'https://creativecommons.org/licenses/by-nc-sa/3.0/',
    'shareurl': 'https://www.jamendo.com/track/$id',
    'musicinfo': <String, Object?>{
      'tags': <String, Object?>{'genres': genres},
    },
  };
}

Map<String, Object?> _artist({
  required String id,
  required String name,
  String? image = 'https://usercontent.jamendo.com?type=artist&id=9001',
  String? joinDate = '2021-03-14',
}) {
  return <String, Object?>{
    'id': id,
    'name': name,
    'image': image,
    'joindate': joinDate,
    'website': 'https://example.org/$id',
    'shareurl': 'https://www.jamendo.com/artist/$id',
  };
}

Map<String, Object?> _album({
  required String id,
  required String name,
  String artistId = '9001',
  String artistName = 'Luna Park',
  String releaseDate = '2024-05-10',
}) {
  return <String, Object?>{
    'id': id,
    'name': name,
    'artist_id': artistId,
    'artist_name': artistName,
    'releasedate': releaseDate,
    'image': 'https://usercontent.jamendo.com?type=album&id=$id',
    'shareurl': 'https://www.jamendo.com/album/$id',
  };
}

void main() {
  const testEnv = JamendoEnvironment(
    clientId: 'test_jamendo_client_id',
    apiBaseUrl: 'https://api.jamendo.com/v3.0',
  );

  group('Phase 3 / Stage 5 — Artist, Album, Genre & Trending Discovery API', () {
    test('1. trending endpoint supports popularity ordering and pagination', () async {
      final capturedUris = <Uri>[];
      final service = JamendoService(
        environment: testEnv,
        fetcher: (uri) async {
          capturedUris.add(uri);
          return JamendoRawResponse(
            statusCode: 200,
            body: _jamendoPayload(<Map<String, Object?>>[
              _track(id: '101', name: 'Rising Pulse'),
              _track(id: '102', name: 'Solar Drift'),
            ]),
          );
        },
      );
      final handler = _buildTestHandler(service);

      final res = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/trending?order=popularity_month&limit=2&offset=2',
          ),
        ),
      );
      expect(res.statusCode, 200);
      final body = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      expect(data['sortBy'], 'popularity_month');
      expect((data['tracks'] as List).length, 2);
      expect((data['pagination'] as Map)['hasMore'], isTrue);
      expect(capturedUris.single.queryParameters['order'], 'popularity_month');
      expect(capturedUris.single.queryParameters['offset'], '2');
    });

    test('2, 3, 9, 10. artist discovery, deduplication, caching, details, and artist tracks', () async {
      var artistListCalls = 0;
      var artistTrackCalls = 0;
      final service = JamendoService(
        environment: testEnv,
        fetcher: (uri) async {
          if (uri.path.endsWith('/artists/')) {
            if (uri.queryParameters['id'] == '9001') {
              return JamendoRawResponse(
                statusCode: 200,
                body: _jamendoPayload(<Map<String, Object?>>[
                  _artist(id: '9001', name: 'Luna Park'),
                ]),
              );
            }
            artistListCalls++;
            return JamendoRawResponse(
              statusCode: 200,
              body: _jamendoPayload(<Map<String, Object?>>[
                _artist(id: '9001', name: 'Luna Park'),
                _artist(id: '9001', name: 'Luna Park Duplicate'), // duplicate ID
                _artist(id: '9002', name: 'Kairo'),
              ]),
            );
          }
          if (uri.path.endsWith('/tracks/') &&
              uri.queryParameters['artist_id'] == '9001') {
            artistTrackCalls++;
            return JamendoRawResponse(
              statusCode: 200,
              body: _jamendoPayload(<Map<String, Object?>>[
                _track(id: '201', name: 'Echoes', artistId: '9001'),
              ]),
            );
          }
          return JamendoRawResponse(statusCode: 200, body: _jamendoPayload(const []));
        },
      );
      final handler = _buildTestHandler(service);

      // Popular artists + duplicate prevention + cache hit on 2nd call
      final r1 = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/artists?limit=10&offset=0')),
      );
      final r2 = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/artists?limit=10&offset=0')),
      );
      expect(r1.statusCode, 200);
      expect(r2.statusCode, 200);
      expect(artistListCalls, 1); // cache hit!

      final d1 = (jsonDecode(await r1.readAsString()) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      final artists = d1['artists'] as List;
      expect(artists.length, 2); // duplicate 9001 stripped
      expect((artists.first as Map)['name'], 'Luna Park');
      expect(d1['rankingSource'], 'jamendo');

      // Artist details
      final detailRes = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/artists/9001')),
      );
      expect(detailRes.statusCode, 200);
      final detailData = (jsonDecode(await detailRes.readAsString()) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect((detailData['artist'] as Map)['joinDate'], '2021-03-14');

      // Artist tracks (preserving Stage 3 licensing & attribution)
      final tracksRes = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/artists/9001/tracks?limit=10&offset=0')),
      );
      expect(tracksRes.statusCode, 200);
      expect(artistTrackCalls, 1);
      final trackData = (jsonDecode(await tracksRes.readAsString()) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      final firstTrack = (trackData['tracks'] as List).first as Map<String, dynamic>;
      expect(firstTrack['licenseName'], 'CC BY-NC-SA 3.0');
      expect(firstTrack['attributionText'], contains('Luna Park'));
    });

    test('4, 5, 8, 9, 10. album discovery, deduplication, pagination cache separation, details & tracks', () async {
      var albumListCalls = 0;
      final service = JamendoService(
        environment: testEnv,
        fetcher: (uri) async {
          if (uri.path.endsWith('/albums/')) {
            if (uri.queryParameters['id'] == '5001') {
              return JamendoRawResponse(
                statusCode: 200,
                body: _jamendoPayload(<Map<String, Object?>>[
                  _album(id: '5001', name: 'Nocturne'),
                ]),
              );
            }
            albumListCalls++;
            final offset = uri.queryParameters['offset'];
            return JamendoRawResponse(
              statusCode: 200,
              body: _jamendoPayload(
                offset == '0'
                    ? <Map<String, Object?>>[
                        _album(id: '5001', name: 'Nocturne'),
                        _album(id: '5001', name: 'Nocturne Dup'),
                      ]
                    : <Map<String, Object?>>[
                        _album(id: '5002', name: 'Daybreak'),
                      ],
              ),
            );
          }
          if (uri.path.endsWith('/tracks/') &&
              uri.queryParameters['album_id'] == '5001') {
            return JamendoRawResponse(
              statusCode: 200,
              body: _jamendoPayload(<Map<String, Object?>>[
                _track(id: '301', name: 'Intro', albumId: '5001'),
                _track(id: '302', name: 'Outro', albumId: '5001'),
              ]),
            );
          }
          return JamendoRawResponse(statusCode: 200, body: _jamendoPayload(const []));
        },
      );
      final handler = _buildTestHandler(service);

      final page0 = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/albums?limit=2&offset=0')),
      );
      final page0Cached = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/albums?limit=2&offset=0')),
      );
      final page1 = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/albums?limit=2&offset=2')),
      );
      expect(page0.statusCode, 200);
      expect(page0Cached.statusCode, 200);
      expect(page1.statusCode, 200);
      expect(albumListCalls, 2); // offset=0 cached, offset=2 fetched separately

      final d0 = (jsonDecode(await page0.readAsString()) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect((d0['albums'] as List).length, 1); // duplicate 5001 removed

      final albumDetail = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/albums/5001')),
      );
      expect(albumDetail.statusCode, 200);

      final albumTracks = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/albums/5001/tracks')),
      );
      expect(albumTracks.statusCode, 200);
      final tracksData = (jsonDecode(await albumTracks.readAsString()) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect((tracksData['tracks'] as List).length, 2);
    });

    test('6 & 7. genre discovery and genre-based track retrieval', () async {
      final service = JamendoService(
        environment: testEnv,
        fetcher: (uri) async {
          if (uri.queryParameters['tags'] == 'ambient') {
            return JamendoRawResponse(
              statusCode: 200,
              body: _jamendoPayload(<Map<String, Object?>>[
                _track(id: '401', name: 'Deep Drift', genres: const ['ambient']),
              ]),
            );
          }
          return JamendoRawResponse(
            statusCode: 200,
            body: _jamendoPayload(<Map<String, Object?>>[
              _track(id: '401', name: 'Deep Drift', genres: const ['ambient', 'electronic']),
            ]),
          );
        },
      );
      final handler = _buildTestHandler(service);

      final genresRes = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/genres')),
      );
      expect(genresRes.statusCode, 200);
      final genresData = (jsonDecode(await genresRes.readAsString()) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect((genresData['genres'] as List).isNotEmpty, isTrue);

      final genreTracksRes = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/genres?genre=ambient')),
      );
      expect(genreTracksRes.statusCode, 200);
      final gtData = (jsonDecode(await genreTracksRes.readAsString()) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      expect(gtData['selectedGenre'], 'ambient');
      expect((gtData['tracks'] as List).length, 1);
    });

    test('11 & 12. upstream failures, invalid JSON, and invalid numeric IDs are handled safely', () async {
      final failingService = JamendoService(
        environment: testEnv,
        fetcher: (_) async => const JamendoRawResponse(
          statusCode: 200,
          body: '{invalid json',
        ),
      );
      final handler = _buildTestHandler(failingService);

      // Invalid artist/album ID -> 400
      final badArtist = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/artists/not-a-number')),
      );
      expect(badArtist.statusCode, 400);

      final badAlbum = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/albums/abc/tracks')),
      );
      expect(badAlbum.statusCode, 400);

      // Invalid upstream JSON -> 503
      final badJson = await handler(
        Request('GET', Uri.parse('http://localhost/api/v1/music/online/artists')),
      );
      expect(badJson.statusCode, 503);
    });
  });
}
