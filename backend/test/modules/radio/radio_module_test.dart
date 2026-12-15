import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryRadioStore implements RadioRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final List<RadioStationRecord> stations = <RadioStationRecord>[];
  final List<CatalogTrackRecord> tracks = <CatalogTrackRecord>[];

  @override
  Future<List<RadioStationRecord>> fetchAccessibleStations({
    String? userId,
  }) async {
    return stations
        .where((s) => s.isPublic || s.isOwnedBy(userId))
        .toList(growable: false);
  }

  @override
  Future<RadioStationRecord?> findStationById(String stationId) async {
    for (final s in stations) {
      if (s.stationId == stationId) return s;
    }
    return null;
  }

  @override
  Future<RadioStationRecord> createStation(RadioStationRecord station) async {
    stations.insert(0, station);
    return station;
  }

  @override
  Future<bool> deleteStation({
    required String stationId,
    required String ownerId,
  }) async {
    final before = stations.length;
    stations.removeWhere(
      (s) => s.stationId == stationId && s.ownerId == ownerId,
    );
    return stations.length < before;
  }

  @override
  Future<List<CatalogTrackRecord>> findTracksByIds(
    List<String> trackIds,
  ) async {
    final byId = <String, CatalogTrackRecord>{
      for (final t in tracks) t.trackId: t,
    };
    return <CatalogTrackRecord>[
      for (final id in trackIds)
        if (byId.containsKey(id)) byId[id]!,
    ];
  }

  @override
  Future<List<CatalogTrackRecord>> findTracksForStation({
    String? artistId,
    List<String> keywords = const <String>[],
    int? minBpm,
    int? maxBpm,
    int limit = 15,
  }) async {
    List<CatalogTrackRecord> filterTracks({required bool enforceBpm}) {
      return tracks.where((t) {
        if (artistId != null && artistId.isNotEmpty && t.artistId != artistId) {
          return false;
        }
        if (enforceBpm) {
          if (minBpm != null && (t.bpm == null || t.bpm! < minBpm)) {
            return false;
          }
          if (maxBpm != null && (t.bpm == null || t.bpm! > maxBpm)) {
            return false;
          }
        }
        if (keywords.isEmpty) return true;
        final haystack = <String>[
          t.title,
          t.artistName,
          ...t.genres,
          ...t.categories,
          ...t.tags,
        ].join(' ').toLowerCase();
        return keywords.any((k) => haystack.contains(k.toLowerCase()));
      }).toList();
    }

    var matches = filterTracks(enforceBpm: true);
    if (matches.isEmpty &&
        (minBpm != null || maxBpm != null) &&
        keywords.isNotEmpty) {
      matches = filterTracks(enforceBpm: false);
    }
    return matches.take(limit).toList(growable: false);
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-radio-module';
  late _InMemoryRadioStore store;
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
      ai: AiProviderConfig(provider: 'catalog_assistant'),
    );

    store = _InMemoryRadioStore();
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

    store.tracks.addAll(const <CatalogTrackRecord>[
      CatalogTrackRecord(
        trackId: 'trk_synth_1',
        title: 'Midnight Arpeggio',
        artistId: 'art_kaelen',
        artistName: 'Kaelen Vance',
        albumTitle: 'Neon Nocturnes',
        audioUrl: 'https://cdn.cadence.local/midnight-arpeggio.mp3',
        durationSeconds: 220,
        bpm: 122,
        genres: <String>['Synthwave', 'Electronic'],
        tags: <String>['neon', 'night', 'drift'],
      ),
      CatalogTrackRecord(
        trackId: 'trk_focus_1',
        title: 'Warm Tape Loop',
        artistId: 'art_nadia',
        artistName: 'Nadia Noor',
        albumTitle: 'Quiet Desk',
        audioUrl: 'https://cdn.cadence.local/warm-tape-loop.mp3',
        durationSeconds: 195,
        bpm: 94,
        genres: <String>['Ambient', 'Lo-Fi'],
        tags: <String>['focus', 'coding', 'chill'],
      ),
    ]);

    store.stations.addAll(<RadioStationRecord>[
      RadioStationRecord(
        stationId: 'rad_featured',
        name: 'Synaptic Infinite Radio',
        category: 'curated',
        description: 'Continuous synthwave and electronic rotation.',
        tagLabel: 'Featured Mix',
        genres: const <String>['Synthwave', 'Electronic'],
        trackIds: const <String>['trk_synth_1'],
        minBpm: 118,
        maxBpm: 128,
        isFeatured: true,
        visibility: 'public',
        updatedAt: DateTime.utc(2026, 4, 1, 10),
      ),
      RadioStationRecord(
        stationId: 'rad_artist_1',
        name: 'Kaelen Vance Radio',
        category: 'artist_radio',
        description: 'Electro-acoustic textures inspired by Kaelen Vance.',
        tagLabel: 'Artist Radio',
        artistId: 'art_kaelen',
        genres: const <String>['Synthwave'],
        trackIds: const <String>['trk_synth_1'],
        visibility: 'public',
        updatedAt: DateTime.utc(2026, 4, 1, 9),
      ),
      RadioStationRecord(
        stationId: 'rad_focus_1',
        name: 'Deep Focus FM',
        category: 'focus',
        description: 'Steady ambient grooves for deep work.',
        tagLabel: 'Focus',
        genres: const <String>['Ambient', 'Lo-Fi'],
        trackIds: const <String>['trk_focus_1'],
        minBpm: 88,
        maxBpm: 100,
        visibility: 'public',
        updatedAt: DateTime.utc(2026, 4, 1, 8),
      ),
      RadioStationRecord(
        stationId: 'rad_private_a',
        name: 'Alice Late Night Tape',
        category: 'custom',
        description: 'Private prompt station',
        seedPrompt: 'chill ambient lo-fi',
        trackIds: const <String>['trk_focus_1'],
        minBpm: 85,
        maxBpm: 105,
        visibility: 'private',
        ownerId: 'usr_a',
        updatedAt: DateTime.utc(2026, 4, 1, 11),
      ),
    ]);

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

    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
    );
    final radioService = RadioService(store);
    final radioController = RadioController(
      service: radioService,
      sessionService: sessionService,
    );
    final radioRoutes = RadioRoutes(
      sessionService: sessionService,
      controller: radioController,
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
        radioRouter: radioRoutes.router,
      ),
    ).buildHandler();
  });

  group('GET /api/v1/radio/stations', () {
    test(
      'guest receives only public stations and never private stations',
      () async {
        final res = await handler(
          Request('GET', Uri.parse('http://localhost/api/v1/radio/stations')),
        );
        expect(res.statusCode, 200);
        final body =
            jsonDecode(await res.readAsString()) as Map<String, dynamic>;
        final data = body['data'] as Map<String, dynamic>;
        final items = (data['stations'] as List<dynamic>)
            .cast<Map<String, dynamic>>();

        expect(data['isAuthenticated'], isFalse);
        expect(items.map((e) => e['id']), isNot(contains('rad_private_a')));
        expect(items.length, 3);
        expect(
          (data['featured'] as Map<String, dynamic>)['id'],
          'rad_featured',
        );
      },
    );

    test('authenticated owner sees public plus own private station, while other users do not', () async {
      final resA = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/radio/stations'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(resA.statusCode, 200);
      final bodyA =
          jsonDecode(await resA.readAsString()) as Map<String, dynamic>;
      final stationsA =
          ((bodyA['data'] as Map<String, dynamic>)['stations'] as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(stationsA.map((e) => e['id']), contains('rad_private_a'));

      final resB = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/radio/stations'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(resB.statusCode, 200);
      final bodyB =
          jsonDecode(await resB.readAsString()) as Map<String, dynamic>;
      final stationsB =
          ((bodyB['data'] as Map<String, dynamic>)['stations'] as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(stationsB.map((e) => e['id']), isNot(contains('rad_private_a')));
    });

    test('filters by category and rejects invalid category with 400', () async {
      final filtered = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost/api/v1/radio/stations?category=artist_radio',
          ),
        ),
      );
      expect(filtered.statusCode, 200);
      final body =
          jsonDecode(await filtered.readAsString()) as Map<String, dynamic>;
      final items =
          ((body['data'] as Map<String, dynamic>)['stations'] as List<dynamic>)
              .cast<Map<String, dynamic>>();
      expect(items.length, 1);
      expect(items.first['id'], 'rad_artist_1');

      final invalid = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/radio/stations?category=unknown'),
        ),
      );
      expect(invalid.statusCode, 400);
    });

    test('rejects invalid bearer token with 401', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/radio/stations'),
          headers: const <String, String>{
            'authorization': 'Bearer invalid.jwt.token',
          },
        ),
      );
      expect(res.statusCode, 401);
    });
  });

  group('GET /api/v1/radio/stations/<stationId>', () {
    test('resolves playable canonical tracks for public station', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/radio/stations/rad_featured'),
        ),
      );
      expect(res.statusCode, 200);
      final body = jsonDecode(await res.readAsString()) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      final tracks = (data['tracks'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(tracks, hasLength(1));
      expect(tracks.first['id'], 'trk_synth_1');
      expect(tracks.first['audioUrl'], isNotEmpty);
    });

    test('enforces ownership on private custom stations (401 guest, 403 non-owner, 200 owner)', () async {
      final guestRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/radio/stations/rad_private_a'),
        ),
      );
      expect(guestRes.statusCode, 401);

      final otherRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/radio/stations/rad_private_a'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(otherRes.statusCode, 403);

      final ownerRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/radio/stations/rad_private_a'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(ownerRes.statusCode, 200);
    });

    test('returns 404 for unknown station ID', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost/api/v1/radio/stations/does_not_exist'),
        ),
      );
      expect(res.statusCode, 404);
    });
  });

  group('POST & DELETE /api/v1/radio/stations', () {
    test('rejects unauthenticated creation with 401', () async {
      final res = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/radio/stations'),
          headers: const <String, String>{'content-type': 'application/json'},
          body: jsonEncode(<String, Object?>{'prompt': 'ambient chill coding'}),
        ),
      );
      expect(res.statusCode, 401);
    });

    test('validates prompt length and BPM bounds with 400', () async {
      final shortPrompt = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/radio/stations'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{'prompt': 'hi'}),
        ),
      );
      expect(shortPrompt.statusCode, 400);

      final badBpm = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/radio/stations'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'prompt': 'synthwave midnight',
            'minBpm': 150,
            'maxBpm': 90,
          }),
        ),
      );
      expect(badBpm.statusCode, 400);
    });

    test('returns 404 without fabricating tracks when no catalog tracks match prompt', () async {
      final res = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/radio/stations'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'prompt': 'baroque harpsichord opera fugue',
          }),
        ),
      );
      expect(res.statusCode, 404);
    });

    test('creates private owner-scoped custom station with real matched tracks and supports owner-only deletion', () async {
      final createRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/radio/stations'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, Object?>{
            'prompt': 'chill ambient coding focus',
            'noveltyRatio': 70,
            'minBpm': 85,
            'maxBpm': 110,
          }),
        ),
      );
      expect(createRes.statusCode, 201);
      final body =
          jsonDecode(await createRes.readAsString()) as Map<String, dynamic>;
      final data = body['data'] as Map<String, dynamic>;
      final station = data['station'] as Map<String, dynamic>;
      final tracks = (data['tracks'] as List<dynamic>)
          .cast<Map<String, dynamic>>();

      final stationId = station['id'] as String;
      expect(station['visibility'], 'private');
      expect(station['isOwned'], isTrue);
      expect(tracks.map((t) => t['id']), contains('trk_focus_1'));

      // Non-owner cannot delete.
      final forbiddenDelete = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost/api/v1/radio/stations/$stationId'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(forbiddenDelete.statusCode, 403);

      // Cannot delete public station.
      final publicDelete = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost/api/v1/radio/stations/rad_featured'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(publicDelete.statusCode, 403);

      // Owner can delete.
      final okDelete = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost/api/v1/radio/stations/$stationId'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(okDelete.statusCode, 200);
    });
  });
}
