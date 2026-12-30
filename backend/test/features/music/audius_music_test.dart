import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

Handler _buildTestHandler({
  required JamendoService jamendoService,
  AudiusService? audiusService,
}) {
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
    serviceAvailabilityProvider: () => <String, Object?>{
      'jamendo': jamendoService.availabilityStatus(),
      if (audiusService != null) 'audius': audiusService.availabilityStatus(),
    },
  );
  final musicRoutes = MusicRoutes(
    controller: MusicController(
      jamendoService: jamendoService,
      audiusService: audiusService,
    ),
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

Map<String, Object?> _sampleAudiusTrack({
  String id = 'ANM13',
  String title = 'Bombay Sunset',
  String artistId = 'u123',
  String artistName = 'Aarav Sound',
  int duration = 185,
  bool isStreamable = true,
  bool isStreamGated = false,
  bool isAvailable = true,
  bool isDelete = false,
  bool accessStream = true,
  String? license = 'All Rights Reserved',
  bool includeArtwork = true,
}) {
  return <String, Object?>{
    'id': id,
    'title': title,
    'duration': duration,
    'genre': 'Electronic',
    'tags': 'bollywood,remix',
    'release_date': '2025-02-14',
    'permalink': '/aarav/bombay-sunset',
    'license': license,
    'is_streamable': isStreamable,
    'is_stream_gated': isStreamGated,
    'is_available': isAvailable,
    'is_delete': isDelete,
    'is_downloadable': true,
    'stream_conditions': isStreamGated
        ? <String, Object?>{'usdc_purchase': <String, Object?>{'price': 100}}
        : null,
    'access': <String, Object?>{'stream': accessStream, 'download': false},
    'artwork': includeArtwork
        ? <String, Object?>{
            '150x150': 'https://creatornode.audius.co/content/abc/150x150.jpg',
            '480x480': 'https://creatornode.audius.co/content/abc/480x480.jpg',
            '1000x1000':
                'https://creatornode.audius.co/content/abc/1000x1000.jpg',
          }
        : null,
    'user': <String, Object?>{
      'id': artistId,
      'name': artistName,
      'handle': 'aarav',
      'profile_picture': <String, Object?>{
        '480x480': 'https://creatornode.audius.co/content/user/480x480.jpg',
      },
      'website': 'https://aarav.example.com',
      'created_at': '2023-01-10T00:00:00Z',
    },
  };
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
  String name = 'Bollywood Nights',
}) {
  return <String, Object?>{
    'id': id,
    'name': name,
    'duration': 210,
    'artist_id': '9001',
    'artist_name': 'Jamendo Artist',
    'album_id': '5001',
    'album_name': 'Demo Album',
    'album_image': 'https://usercontent.jamendo.com?type=album&id=5001&width=400',
    'audio': 'https://prod-1.storage.jamendo.com/?trackid=$id&format=mp32',
    'audiodownload_allowed': false,
    'musicinfo': <String, Object?>{
      'tags': <String, Object?>{'genres': <String>['world']},
    },
  };
}

void main() {
  group('AudiusEnvironment', () {
    test('loads API key and base URL from environment without Bearer token', () {
      final env = EnvironmentConfig.fromMap(<String, String>{
        'AUDIUS_API_KEY': 'test_audius_api_key_value',
        'AUDIUS_API_BASE_URL': 'https://api.audius.co/v1/',
        'AUDIUS_TIMEOUT_SECONDS': '15',
      });
      final audiusEnv = AudiusEnvironment.fromEnvironment(env);

      expect(audiusEnv.isConfigured, isTrue);
      expect(audiusEnv.apiKey, 'test_audius_api_key_value');
      expect(audiusEnv.apiBaseUrl, 'https://api.audius.co/v1');
      expect(audiusEnv.timeoutSeconds, 15);
      expect(() => audiusEnv.validate(), returnsNormally);
    });

    test('throws StateError when AUDIUS_API_KEY is missing', () {
      final env = EnvironmentConfig.fromMap(const <String, String>{});
      final audiusEnv = AudiusEnvironment.fromEnvironment(env);

      expect(audiusEnv.isConfigured, isFalse);
      expect(() => audiusEnv.validate(), throwsStateError);
    });

    test('rejects placeholder key and non-HTTPS URL in production', () {
      final placeholderEnv = AudiusEnvironment(
        apiKey: 'YOUR_API_KEY',
        apiBaseUrl: 'https://api.audius.co/v1',
      );
      expect(
        () => placeholderEnv.validate(isProduction: true),
        throwsStateError,
      );

      final httpEnv = AudiusEnvironment(
        apiKey: 'real_key_1234567890',
        apiBaseUrl: 'http://api.audius.co/v1',
      );
      expect(() => httpEnv.validate(isProduction: true), throwsStateError);
    });
  });

  group('OnlineTrack.fromAudiusJson', () {
    test('normalizes Audius track metadata without persisting CDN stream URL', () {
      final track = OnlineTrack.fromAudiusJson(_sampleAudiusTrack());
      expect(track.id, 'ANM13');
      expect(track.sourceTrackId, 'ANM13');
      expect(track.source, 'audius');
      expect(track.name, 'Bombay Sunset');
      expect(track.artistName, 'Aarav Sound');
      expect(track.durationSeconds, 185);
      expect(
        track.audioUrl,
        '/api/v1/music/online/audius/tracks/ANM13/stream',
      );
      expect(track.isStreamable, isTrue);
      expect(track.audioDownloadAllowed, isFalse);
      expect(track.audioDownloadUrl, isNull);
      expect(track.licenseName, 'All Rights Reserved');
      expect(track.shareUrl, 'https://audius.co/aarav/bombay-sunset');
      expect(track.attributionText, contains('via Audius'));
    });

    test('marks gated or unavailable Audius tracks as non-streamable', () {
      final gated = OnlineTrack.fromAudiusJson(
        _sampleAudiusTrack(isStreamGated: true),
      );
      expect(gated.isStreamable, isFalse);
      expect(gated.audioUrl, isEmpty);

      final denied = OnlineTrack.fromAudiusJson(
        _sampleAudiusTrack(accessStream: false),
      );
      expect(denied.isStreamable, isFalse);

      final missingArt = OnlineTrack.fromAudiusJson(
        _sampleAudiusTrack(includeArtwork: false),
      );
      expect(missingArt.albumImage, isNull);
      expect(missingArt.isStreamable, isTrue);
    });
  });

  group('AudiusService & MusicRoutes integration', () {
    late JamendoService jamendoOk;

    setUp(() {
      jamendoOk = JamendoService(
        environment: const JamendoEnvironment(clientId: 'jamendo_test_id'),
        fetcher: (_) async => JamendoRawResponse(
          statusCode: 200,
          body: _jamendoPayload(<Map<String, Object?>>[
            _sampleJamendoTrack(),
          ]),
        ),
      );
    });

    test('sends x-api-key header, filters gated tracks, and resolves stream URL', () async {
      final capturedHeaders = <Map<String, String>>[];
      final audiusService = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'secret_audius_key_abc'),
        fetcher: (uri, {required headers, required followRedirects}) async {
          capturedHeaders.add(Map<String, String>.from(headers));
          if (uri.path.endsWith('/tracks/search')) {
            return AudiusRawResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'data': <Map<String, Object?>>[
                  _sampleAudiusTrack(id: 'ok1', title: 'Bollywood Beat'),
                  _sampleAudiusTrack(
                    id: 'gated1',
                    title: 'Gated Track',
                    isStreamGated: true,
                  ),
                ],
              }),
            );
          }
          if (uri.path.endsWith('/tracks/ok1')) {
            return AudiusRawResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'data': _sampleAudiusTrack(id: 'ok1', title: 'Bollywood Beat'),
              }),
            );
          }
          if (uri.path.endsWith('/tracks/ok1/stream')) {
            expect(followRedirects, isFalse);
            return const AudiusRawResponse(
              statusCode: 302,
              body: '',
              headers: <String, String>{
                'location': 'https://creatornode.audius.co/tracks/cid/stream',
                'content-type': 'audio/mpeg',
              },
            );
          }
          return const AudiusRawResponse(statusCode: 404, body: '{}');
        },
      );

      final handler = _buildTestHandler(
        jamendoService: jamendoOk,
        audiusService: audiusService,
      );

      // 1. Search Audius tracks
      final searchRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/search?q=Bollywood',
          ),
        ),
      );
      expect(searchRes.statusCode, 200);
      final searchJson =
          jsonDecode(await searchRes.readAsString()) as Map<String, dynamic>;
      final tracks = (searchJson['data'] as Map)['tracks'] as List;
      expect(tracks, hasLength(1));
      expect((tracks.first as Map)['id'], 'ok1');
      expect((tracks.first as Map)['source'], 'audius');
      expect(capturedHeaders.first['x-api-key'], 'secret_audius_key_abc');
      expect(capturedHeaders.first.containsKey('Authorization'), isFalse);

      // 2. Stream redirect (302)
      final streamRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/tracks/ok1/stream',
          ),
        ),
      );
      expect(streamRes.statusCode, 302);
      expect(
        streamRes.headers['location'],
        'https://creatornode.audius.co/tracks/cid/stream',
      );
      expect(streamRes.headers['cache-control'], 'no-store');

      // 3. Stream JSON resolution
      final streamJsonRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/tracks/ok1/stream?format=json',
          ),
        ),
      );
      expect(streamJsonRes.statusCode, 200);
      final streamPayload =
          jsonDecode(await streamJsonRes.readAsString()) as Map<String, dynamic>;
      expect(
        (streamPayload['data'] as Map)['streamUrl'],
        'https://creatornode.audius.co/tracks/cid/stream',
      );
    });

    test('handles missing API key, invalid API key (401), timeout, 429, empty search, and gated stream', () async {
      // Missing API key -> 503
      final unconfigured = AudiusService(
        environment: const AudiusEnvironment(apiKey: ''),
      );
      final handlerUnconfigured = _buildTestHandler(
        jamendoService: jamendoOk,
        audiusService: unconfigured,
      );
      final missingRes = await handlerUnconfigured(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/search?q=Hindi',
          ),
        ),
      );
      expect(missingRes.statusCode, 503);

      // Invalid API key (401) -> 503 without leaking key
      final invalidKeyService = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'bad_secret_key_xyz'),
        fetcher: (_, {required headers, required followRedirects}) async =>
            const AudiusRawResponse(statusCode: 401, body: '{"error":"unauthorized"}'),
      );
      final invalidRes = await _buildTestHandler(
        jamendoService: jamendoOk,
        audiusService: invalidKeyService,
      )(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/search?q=Hindi',
          ),
        ),
      );
      expect(invalidRes.statusCode, 503);
      final invalidBody = await invalidRes.readAsString();
      expect(invalidBody, isNot(contains('bad_secret_key_xyz')));

      // Timeout -> 503
      final timeoutService = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'test_key'),
        fetcher: (_, {required headers, required followRedirects}) =>
            Future<AudiusRawResponse>.error(TimeoutException('timed out')),
      );
      final timeoutRes = await _buildTestHandler(
        jamendoService: jamendoOk,
        audiusService: timeoutService,
      )(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/search?q=Urdu',
          ),
        ),
      );
      expect(timeoutRes.statusCode, 503);

      // Rate limit (429) -> 429
      final rateLimitedService = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'test_key'),
        fetcher: (_, {required headers, required followRedirects}) async =>
            const AudiusRawResponse(statusCode: 429, body: 'Too Many Requests'),
      );
      final rateLimitRes = await _buildTestHandler(
        jamendoService: jamendoOk,
        audiusService: rateLimitedService,
      )(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/search?q=Punjabi',
          ),
        ),
      );
      expect(rateLimitRes.statusCode, 429);

      // Empty search -> 200 with []
      final emptyService = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'test_key'),
        fetcher: (_, {required headers, required followRedirects}) async =>
            const AudiusRawResponse(statusCode: 200, body: '{"data":[]}'),
      );
      final emptyRes = await _buildTestHandler(
        jamendoService: jamendoOk,
        audiusService: emptyService,
      )(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/search?q=NoMatch',
          ),
        ),
      );
      expect(emptyRes.statusCode, 200);
      final emptyJson =
          jsonDecode(await emptyRes.readAsString()) as Map<String, dynamic>;
      expect((emptyJson['data'] as Map)['tracks'], isEmpty);

      // Gated track stream -> 403 Forbidden
      final gatedService = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'test_key'),
        fetcher: (_, {required headers, required followRedirects}) async =>
            AudiusRawResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'data': _sampleAudiusTrack(id: 'g1', isStreamGated: true),
              }),
            ),
      );
      final gatedRes = await _buildTestHandler(
        jamendoService: jamendoOk,
        audiusService: gatedService,
      )(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/tracks/g1/stream',
          ),
        ),
      );
      expect(gatedRes.statusCode, 403);
    });

    test('Audius failure does NOT affect Jamendo in provider=all or default search', () async {
      final failingAudius = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'test_key'),
        fetcher: (_, {required headers, required followRedirects}) =>
            Future<AudiusRawResponse>.error(
              const SocketException('Audius unreachable'),
            ),
      );

      final handler = _buildTestHandler(
        jamendoService: jamendoOk,
        audiusService: failingAudius,
      );

      // Combined search still returns Jamendo results with isolated status
      final combinedRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/search?q=Bollywood&provider=all',
          ),
        ),
      );
      expect(combinedRes.statusCode, 200);
      final combinedJson =
          jsonDecode(await combinedRes.readAsString()) as Map<String, dynamic>;
      final data = combinedJson['data'] as Map<String, dynamic>;
      expect((data['providerStatus'] as Map)['jamendo'], 'ok');
      expect((data['providerStatus'] as Map)['audius'], 'error');
      expect((data['tracks'] as List), hasLength(1));
      expect(((data['tracks'] as List).first as Map)['source'], 'jamendo');

      // Default Jamendo search remains completely unaffected
      final jamendoRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/search?q=Bollywood',
          ),
        ),
      );
      expect(jamendoRes.statusCode, 200);
    });

    test('supports Audius artist and playlist search, details, and tracks', () async {
      final audiusService = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'test_key'),
        fetcher: (uri, {required headers, required followRedirects}) async {
          if (uri.path.endsWith('/users/search')) {
            return AudiusRawResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'data': <Map<String, Object?>>[
                  <String, Object?>{
                    'id': 'u77',
                    'name': 'Desi Beats',
                    'handle': 'desibeats',
                  },
                ],
              }),
            );
          }
          if (uri.path.endsWith('/users/u77')) {
            return AudiusRawResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'data': <String, Object?>{
                  'id': 'u77',
                  'name': 'Desi Beats',
                  'handle': 'desibeats',
                },
              }),
            );
          }
          if (uri.path.endsWith('/playlists/search')) {
            return AudiusRawResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'data': <Map<String, Object?>>[
                  <String, Object?>{
                    'id': 'pl99',
                    'playlist_name': 'Bollywood Essentials',
                    'track_count': 12,
                    'user': <String, Object?>{
                      'id': 'u77',
                      'name': 'Desi Beats',
                    },
                  },
                ],
              }),
            );
          }
          if (uri.path.endsWith('/playlists/pl99/tracks')) {
            return AudiusRawResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'data': <Map<String, Object?>>[
                  _sampleAudiusTrack(id: 't1', title: 'Playlist Song 1'),
                ],
              }),
            );
          }
          return const AudiusRawResponse(statusCode: 404, body: '{}');
        },
      );

      final handler = _buildTestHandler(
        jamendoService: jamendoOk,
        audiusService: audiusService,
      );

      final artistRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/artists/search?q=Desi',
          ),
        ),
      );
      expect(artistRes.statusCode, 200);
      final artistBody =
          jsonDecode(await artistRes.readAsString()) as Map<String, dynamic>;
      expect(((artistBody['data'] as Map)['artists'] as List), hasLength(1));

      final plRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/playlists/search?q=Bollywood',
          ),
        ),
      );
      expect(plRes.statusCode, 200);
      final plBody =
          jsonDecode(await plRes.readAsString()) as Map<String, dynamic>;
      expect(((plBody['data'] as Map)['playlists'] as List), hasLength(1));

      final plTracksRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/music/online/audius/playlists/pl99/tracks',
          ),
        ),
      );
      expect(plTracksRes.statusCode, 200);
      final plTracksBody =
          jsonDecode(await plTracksRes.readAsString()) as Map<String, dynamic>;
      expect(((plTracksBody['data'] as Map)['tracks'] as List), hasLength(1));
    });

    test('enforces cache TTL expiration, circuit breaker fast-fail, and stream resolution failure handling', () async {
      // 1. Cache hit & TTL expiration
      var searchCalls = 0;
      final cachedAudius = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'test_key'),
        searchCacheTtl: const Duration(milliseconds: 80),
        fetcher: (uri, {required headers, required followRedirects}) async {
          searchCalls++;
          return AudiusRawResponse(
            statusCode: 200,
            body: jsonEncode(<String, Object?>{
              'data': <Map<String, Object?>>[
                _sampleAudiusTrack(id: 'c1', title: 'Cache Track'),
              ],
            }),
          );
        },
      );
      await cachedAudius.searchTracks(query: 'Cache');
      await cachedAudius.searchTracks(query: 'Cache');
      expect(searchCalls, 1, reason: 'Duplicate search within TTL should hit cache');

      await Future<void>.delayed(const Duration(milliseconds: 110));
      await cachedAudius.searchTracks(query: 'Cache');
      expect(searchCalls, 2, reason: 'Expired cache entry must re-fetch upstream');

      // 2. Circuit breaker opens after repeated failures and fast-fails without hitting upstream
      var failingCalls = 0;
      final breaker = CircuitBreaker(
        failureThreshold: 2,
        resetTimeout: const Duration(minutes: 1),
      );
      final brokenAudius = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'test_key'),
        circuitBreaker: breaker,
        fetcher: (_, {required headers, required followRedirects}) async {
          failingCalls++;
          return const AudiusRawResponse(statusCode: 503, body: 'upstream down');
        },
      );
      await expectLater(
        () => brokenAudius.searchTracks(query: 'a'),
        throwsA(isA<ServiceUnavailableException>()),
      );
      await expectLater(
        () => brokenAudius.searchTracks(query: 'b'),
        throwsA(isA<ServiceUnavailableException>()),
      );
      final callsWhenOpened = failingCalls;
      expect(breaker.state, CircuitBreakerState.open);
      await expectLater(
        () => brokenAudius.searchTracks(query: 'c'),
        throwsA(
          isA<ServiceUnavailableException>().having(
            (e) => e.code,
            'code',
            'audius_circuit_open',
          ),
        ),
      );
      expect(
        failingCalls,
        callsWhenOpened,
        reason: 'Open circuit must fast-fail without calling upstream',
      );

      // 3. Stream resolution failure (404 / invalid redirect)
      final brokenStreamAudius = AudiusService(
        environment: const AudiusEnvironment(apiKey: 'test_key'),
        fetcher: (uri, {required headers, required followRedirects}) async {
          if (uri.path.endsWith('/tracks/s1')) {
            return AudiusRawResponse(
              statusCode: 200,
              body: jsonEncode(<String, Object?>{
                'data': _sampleAudiusTrack(id: 's1'),
              }),
            );
          }
          return const AudiusRawResponse(
            statusCode: 302,
            body: '',
            headers: <String, String>{'location': 'http://127.0.0.1/evil.mp3'},
          );
        },
      );
      await expectLater(
        () => brokenStreamAudius.resolveStreamUrl('s1'),
        throwsA(
          isA<ServiceUnavailableException>().having(
            (e) => e.code,
            'code',
            'audius_invalid_stream_url',
          ),
        ),
      );
    });
  });
}
