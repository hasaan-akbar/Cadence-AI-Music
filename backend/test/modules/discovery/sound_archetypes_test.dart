import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryArchetypeStore
    implements DiscoveryRadarRepository, SessionRepository {
  final Map<String, CatalogTrackRecord> tracks = <String, CatalogTrackRecord>{};
  final Map<String, RadarUserPreferenceSnapshot> prefsByUser =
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
    return tracks.values.take(limit).toList(growable: false);
  }

  @override
  Future<Map<String, RadarArtistProfileRecord>> fetchArtistsByIds(
    Iterable<String> artistIds,
  ) async => const <String, RadarArtistProfileRecord>{};

  @override
  Future<RadarUserPreferenceSnapshot> fetchUserPreferenceSnapshot(
    String userId,
  ) async => prefsByUser[userId] ?? const RadarUserPreferenceSnapshot();

  @override
  Future<Set<String>> fetchLikedTrackIds(String userId) async =>
      Set<String>.from(likesByUser[userId] ?? const <String>{});

  @override
  Future<List<CatalogTrackRecord>> fetchRecentlyPlayedTracks(
    String userId, {
    int limit = 12,
  }) async {
    final ids = historyByUser[userId] ?? const <String>[];
    return <CatalogTrackRecord>[
      for (final id in ids)
        if (tracks.containsKey(id)) tracks[id]!,
    ];
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-sound-archetypes-tests';
  late _InMemoryArchetypeStore store;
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

    store = _InMemoryArchetypeStore();
    store.users['usr_1'] = const AuthUserRecord(
      userId: 'usr_1',
      email: 'archetypes@cadence.ai',
      displayName: 'Aria Vance',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses_1'] = AuthSessionRecord(
      sessionId: 'ses_1',
      userId: 'usr_1',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    store.prefsByUser['usr_1'] = const RadarUserPreferenceSnapshot(
      favoriteGenres: <String>['Synthwave', 'Tape Lo-Fi'],
    );

    store.tracks['trk_synth'] = const CatalogTrackRecord(
      trackId: 'trk_synth',
      title: 'Midnight Resonance',
      artistId: 'art_1',
      artistName: 'Kaelen Vance',
      audioUrl: '/api/v1/media/trk_synth/stream',
      durationSeconds: 252,
      genres: <String>['Synthwave'],
      categories: <String>['Late Night'],
      bpm: 124,
      isAiSynthesized: true,
      trendingScore: 950,
    );
    store.tracks['trk_lofi'] = const CatalogTrackRecord(
      trackId: 'trk_lofi',
      title: 'Analog Memories',
      artistId: 'art_2',
      artistName: 'Static Reverie',
      audioUrl: '/api/v1/media/trk_lofi/stream',
      durationSeconds: 198,
      genres: <String>['Tape Lo-Fi'],
      categories: <String>['Chill'],
      bpm: 84,
      isAiSynthesized: false,
      trendingScore: 760,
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
      archetypesController: SoundArchetypesController(
        archetypesService: SoundArchetypesService(store),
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

  group('GET /api/v1/discovery/archetypes', () {
    test('returns documented SRS Screen 35 archetype categories enriched with real catalog tracks for guests', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/discovery/archetypes'),
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;

      expect(data['activeTag'], 'All');
      expect(data['isPersonalized'], isFalse);
      expect(data['selectedArchetypeIds'], isEmpty);
      expect(data['totalCatalogTracks'], 2);

      final archetypes = (data['archetypes'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(archetypes, hasLength(6));
      final synth = archetypes.firstWhere((a) => a['id'] == 'synthwave');
      expect(synth['archetypeTitle'], 'Nocturnal Architect');
      expect(synth['trackCount'], 1);
      expect(synth['averageBpm'], 124);
      expect((synth['previewTracks'] as List<Object?>), hasLength(1));
    });

    test('pre-selects matching archetypes and computes honest equilibrium for authenticated users', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/discovery/archetypes'),
          headers: <String, String>{'authorization': 'Bearer $validToken'},
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;

      expect(data['isPersonalized'], isTrue);
      expect(
        data['selectedArchetypeIds'],
        containsAll(<String>['synthwave', 'lofi_ambient']),
      );

      final equilibrium = data['equilibrium'] as Map<String, Object?>;
      expect(equilibrium['selectedCount'], 2);
      expect(equilibrium['matchedTrackCount'], 2);
      expect(equilibrium['averageBpm'], 104);
      expect(equilibrium['aiSynthesizedRatio'], 0.5);
    });

    test(
      'filters by live tag and rejects invalid limit/token cleanly',
      () async {
        final filtered = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/discovery/archetypes?tag=Acoustic%20Soul',
            ),
          ),
        );
        expect(filtered.statusCode, 200);
        final data =
            (jsonDecode(await filtered.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        final list = (data['archetypes'] as List<Object?>)
            .cast<Map<String, Object?>>();
        expect(list, hasLength(1));
        expect(list.first['id'], 'acoustic_soul');

        final badLimit = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/discovery/archetypes?limit=99',
            ),
          ),
        );
        expect(badLimit.statusCode, 400);

        final badToken = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/discovery/archetypes'),
            headers: const <String, String>{
              'authorization': 'Bearer invalid.jwt',
            },
          ),
        );
        expect(badToken.statusCode, 401);
      },
    );
  });
}
