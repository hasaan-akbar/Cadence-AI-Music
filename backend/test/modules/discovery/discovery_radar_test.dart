import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryRadarStore
    implements DiscoveryRadarRepository, SessionRepository {
  final Map<String, CatalogTrackRecord> tracks = <String, CatalogTrackRecord>{};
  final Map<String, RadarArtistProfileRecord> artists =
      <String, RadarArtistProfileRecord>{};
  final Map<String, RadarUserPreferenceSnapshot> preferencesByUser =
      <String, RadarUserPreferenceSnapshot>{};
  final Map<String, Set<String>> likesByUser = <String, Set<String>>{};
  final Map<String, List<String>> historyByUser = <String, List<String>>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};

  @override
  Future<List<CatalogTrackRecord>> fetchRadarCatalogTracks({
    bool onlyAiSynthesized = false,
    int? minBpm,
    int? maxBpm,
    int limit = 60,
  }) async {
    final filtered = tracks.values.where((t) {
      if (onlyAiSynthesized && !t.isAiSynthesized) return false;
      if (minBpm != null && (t.bpm == null || t.bpm! < minBpm)) return false;
      if (maxBpm != null && (t.bpm == null || t.bpm! > maxBpm)) return false;
      return true;
    }).toList()..sort((a, b) => b.trendingScore.compareTo(a.trendingScore));
    return filtered.take(limit).toList(growable: false);
  }

  @override
  Future<Map<String, RadarArtistProfileRecord>> fetchArtistsByIds(
    Iterable<String> artistIds,
  ) async {
    return <String, RadarArtistProfileRecord>{
      for (final id in artistIds)
        if (artists.containsKey(id)) id: artists[id]!,
    };
  }

  @override
  Future<RadarUserPreferenceSnapshot> fetchUserPreferenceSnapshot(
    String userId,
  ) async => preferencesByUser[userId] ?? const RadarUserPreferenceSnapshot();

  @override
  Future<Set<String>> fetchLikedTrackIds(String userId) async =>
      Set<String>.from(likesByUser[userId] ?? const <String>{});

  @override
  Future<List<CatalogTrackRecord>> fetchRecentlyPlayedTracks(
    String userId, {
    int limit = 12,
  }) async {
    final ids = historyByUser[userId] ?? const <String>[];
    final result = <CatalogTrackRecord>[];
    for (final id in ids) {
      final track = tracks[id];
      if (track != null) {
        result.add(track);
        if (result.length >= limit) break;
      }
    }
    return result;
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-discovery-radar-tests';
  late _InMemoryRadarStore store;
  late String validToken;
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

    store = _InMemoryRadarStore();
    store.users['usr_1'] = const AuthUserRecord(
      userId: 'usr_1',
      email: 'radar@cadence.ai',
      displayName: 'Maya Lin',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses_1'] = AuthSessionRecord(
      sessionId: 'ses_1',
      userId: 'usr_1',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    store.preferencesByUser['usr_1'] = const RadarUserPreferenceSnapshot(
      favoriteGenres: <String>['Tape Lo-Fi'],
      preferredLanguage: 'en',
    );
    store.likesByUser['usr_1'] = <String>{'trk_synth'};
    store.historyByUser['usr_1'] = <String>['trk_ambient'];

    store.artists['art_1'] = const RadarArtistProfileRecord(
      artistId: 'art_1',
      name: 'Static Reverie',
      bio: 'Warm cassette tape loops and modular ambient acoustics.',
      genres: <String>['Tape Lo-Fi'],
    );
    store.artists['art_2'] = const RadarArtistProfileRecord(
      artistId: 'art_2',
      name: 'Lyra Collective',
      bio: 'Nocturnal synth arpeggios calibrated for deep flow.',
      genres: <String>['Synthwave'],
    );

    store.tracks['trk_lofi'] = const CatalogTrackRecord(
      trackId: 'trk_lofi',
      title: 'Analog Memories',
      artistId: 'art_1',
      artistName: 'Static Reverie',
      albumId: 'alb_1',
      albumTitle: 'Tape Horizons',
      audioUrl: '/api/v1/media/trk_lofi/stream',
      durationSeconds: 198,
      genres: <String>['Tape Lo-Fi'],
      categories: <String>['Late Night', 'Focus & Flow'],
      bpm: 84,
      isAiSynthesized: true,
      trendingScore: 760,
      playCount: 4200,
    );
    store.tracks['trk_synth'] = const CatalogTrackRecord(
      trackId: 'trk_synth',
      title: 'Vector Horizon',
      artistId: 'art_2',
      artistName: 'Lyra Collective',
      audioUrl: '/api/v1/media/trk_synth/stream',
      durationSeconds: 230,
      genres: <String>['Synthwave'],
      categories: <String>['Energy & Focus'],
      bpm: 128,
      isAiSynthesized: true,
      trendingScore: 980,
      playCount: 240000,
    );
    store.tracks['trk_ambient'] = const CatalogTrackRecord(
      trackId: 'trk_ambient',
      title: 'Submerged Forest',
      artistId: 'art_3',
      artistName: 'Kaelen Vance',
      audioUrl: '/api/v1/media/trk_ambient/stream',
      durationSeconds: 260,
      genres: <String>['Ambient Drone'],
      categories: <String>['Late Night', 'Chill'],
      bpm: 64,
      isAiSynthesized: false,
      trendingScore: 680,
      playCount: 9100,
    );

    final jwtService = JwtTokenService(security);
    validToken = jwtService.issueAccessToken(
      userId: 'usr_1',
      sessionId: 'ses_1',
      role: 'listener',
      expiresIn: const Duration(minutes: 15),
    );

    final sessionService = AuthSessionService(
      tokenService: jwtService,
      sessionRepository: store,
    );
    final discoveryRoutes = DiscoveryRoutes(
      radarController: DiscoveryRadarController(
        radarService: DiscoveryRadarService(store),
        sessionService: sessionService,
      ),
    );

    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        discoveryRouter: discoveryRoutes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  group('GET /api/v1/discovery/radar', () {
    test('returns guest catalog radar with topology, creators, and separated sample prompts', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/discovery/radar'),
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;

      expect(data['mode'], 'radar_feed');
      expect(data['dataSource'], 'catalog');
      expect(data['isPersonalized'], isFalse);
      expect(data['favoriteGenres'], isEmpty);

      final telemetry = data['telemetry'] as Map<String, Object?>;
      expect(telemetry['catalogTrackCount'], 3);
      expect(telemetry['clusterCount'], 3);
      expect(telemetry['calibrationLabel'], 'Catalog Live');

      final featured = data['featuredDrop'] as Map<String, Object?>;
      expect(featured['trackId'], 'trk_synth');
      expect(featured['matchLabel'], 'Catalog Pick');

      final topology = data['topology'] as Map<String, Object?>;
      final nodes = (topology['nodes'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(nodes, hasLength(3));
      expect(nodes.every((n) => n['affinityBand'] == 'outer'), isTrue);

      final samplePrompts = (data['samplePrompts'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(samplePrompts, isNotEmpty);
      expect(samplePrompts.every((p) => p['isDemoSample'] == true), isTrue);
    });

    test('personalizes radar drop, core topology ring, and creators using authenticated user preferences', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/discovery/radar'),
          headers: <String, String>{'authorization': 'Bearer $validToken'},
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;

      expect(data['isPersonalized'], isTrue);
      expect(data['favoriteGenres'], <String>['Tape Lo-Fi']);

      final telemetry = data['telemetry'] as Map<String, Object?>;
      expect(telemetry['calibrationLabel'], 'Taste + History');
      expect(telemetry['matchedPreferenceCount'], 1);

      // Preference-matched Tape Lo-Fi track ranks first as the featured drop.
      final featured = data['featuredDrop'] as Map<String, Object?>;
      expect(featured['trackId'], 'trk_lofi');
      expect(featured['matchLabel'], 'Preference Match');
      expect(featured['reason'], 'Because you like Tape Lo-Fi');

      // Preferred cluster is plotted in the core inner ring.
      final nodes =
          ((data['topology'] as Map<String, Object?>)['nodes'] as List<Object?>)
              .cast<Map<String, Object?>>();
      final lofiNode = nodes.firstWhere((n) => n['label'] == 'Tape Lo-Fi');
      expect(lofiNode['isPreferred'], isTrue);
      expect(lofiNode['affinityBand'], 'core');

      // Creator record is enriched with real MongoDB artist biography.
      final creators = (data['creators'] as List<Object?>)
          .cast<Map<String, Object?>>();
      final staticReverie = creators.firstWhere(
        (c) => c['artistId'] == 'art_1',
      );
      expect(staticReverie['name'], 'Static Reverie');
      expect(
        staticReverie['bio'],
        'Warm cassette tape loops and modular ambient acoustics.',
      );
    });

    test('supports emerging_syntheses, global_frequencies, cluster, and BPM range filtering', () async {
      // Emerging syntheses excludes non-AI catalog tracks.
      final emergingRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/discovery/radar?mode=emerging_syntheses',
          ),
        ),
      );
      expect(emergingRes.statusCode, 200);
      final emergingData =
          (jsonDecode(await emergingRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final emergingBites = (emergingData['quickBites'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(emergingBites, hasLength(2));
      expect(emergingBites.every((b) => b['isAiSynthesized'] == true), isTrue);

      // Global frequencies ranks highest playCount / trending track first even
      // for authenticated user with Tape Lo-Fi preference.
      final globalRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/discovery/radar?mode=global_frequencies',
          ),
          headers: <String, String>{'authorization': 'Bearer $validToken'},
        ),
      );
      expect(globalRes.statusCode, 200);
      final globalData =
          (jsonDecode(await globalRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final globalFeatured = globalData['featuredDrop'] as Map<String, Object?>;
      expect(globalFeatured['trackId'], 'trk_synth');
      expect(globalFeatured['matchLabel'], 'Global Frequency');

      // BPM range + cluster narrows quickBites cleanly.
      final bpmRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/discovery/radar?minBpm=60&maxBpm=90&cluster=Ambient%20Drone',
          ),
        ),
      );
      expect(bpmRes.statusCode, 200);
      final bpmData =
          (jsonDecode(await bpmRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(bpmData['activeCluster'], 'Ambient Drone');
      final bpmBites = (bpmData['quickBites'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(bpmBites, hasLength(1));
      expect(bpmBites.first['trackId'], 'trk_ambient');
    });

    test('rejects invalid query parameters with 400 and invalid bearer tokens with 401', () async {
      final badMode = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/discovery/radar?mode=unknown_mode',
          ),
        ),
      );
      expect(badMode.statusCode, 400);

      final badBpm = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/discovery/radar?minBpm=140&maxBpm=90',
          ),
        ),
      );
      expect(badBpm.statusCode, 400);

      final badToken = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/discovery/radar'),
          headers: const <String, String>{
            'authorization': 'Bearer invalid.jwt.token',
          },
        ),
      );
      expect(badToken.statusCode, 401);
    });
  });
}
