import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryInsightsRepository implements InsightsRepository {
  _InMemoryInsightsRepository({
    required this.events,
    required this.tracks,
    required this.artists,
    required this.likedCounts,
    required this.prompts,
  });

  final List<ListeningEventRecord> events;
  final Map<String, InsightsTrackMetadata> tracks;
  final Map<String, InsightsArtistMetadata> artists;
  final Map<String, int> likedCounts;
  final Map<String, List<InsightsPromptRecord>> prompts;
  final Map<String, ListeningInsightsSnapshot> savedSnapshots =
      <String, ListeningInsightsSnapshot>{};

  @override
  Future<List<ListeningEventRecord>> fetchUserListeningEvents({
    required String userId,
    DateTime? sinceUtc,
  }) async {
    return events.where((event) {
      if (event.userId != userId) return false;
      if (sinceUtc != null && event.playedAt.isBefore(sinceUtc)) return false;
      return true;
    }).toList()..sort((a, b) => a.playedAt.compareTo(b.playedAt));
  }

  @override
  Future<Map<String, InsightsTrackMetadata>> fetchTracksByIds(
    Set<String> trackIds,
  ) async {
    return <String, InsightsTrackMetadata>{
      for (final id in trackIds)
        if (tracks.containsKey(id)) id: tracks[id]!,
    };
  }

  @override
  Future<Map<String, InsightsArtistMetadata>> fetchArtistsByIds(
    Set<String> artistIds,
  ) async {
    return <String, InsightsArtistMetadata>{
      for (final id in artistIds)
        if (artists.containsKey(id)) id: artists[id]!,
    };
  }

  @override
  Future<int> countUserLikedTracks(String userId) async {
    return likedCounts[userId] ?? 0;
  }

  @override
  Future<List<InsightsPromptRecord>> fetchUserAiPrompts({
    required String userId,
    DateTime? sinceUtc,
  }) async {
    final list = prompts[userId] ?? const <InsightsPromptRecord>[];
    return list
        .where((p) => sinceUtc == null || !p.createdAt.isBefore(sinceUtc))
        .toList(growable: false);
  }

  @override
  Future<void> saveInsightsSnapshot(ListeningInsightsSnapshot snapshot) async {
    savedSnapshots['${snapshot.userId}::${snapshot.period}'] = snapshot;
  }
}

class _StubSessionRepository implements SessionRepository {
  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async => null;

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => null;
}

void main() {
  const testSecret = 'test-signing-secret-insights-module-only';
  late Handler handler;
  late _InMemoryInsightsRepository repo;
  final fixedNow = DateTime.utc(2026, 12, 15, 16, 0, 0);

  String signToken(String userId) {
    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': 'ses_ins_01',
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

    repo = _InMemoryInsightsRepository(
      events: <ListeningEventRecord>[
        // User A: 2 plays inside same session today at 14:00 UTC + 1 play 2 days ago
        ListeningEventRecord(
          userId: 'usr_a',
          trackId: 'trk_1',
          listenedSeconds: 300,
          playedAt: DateTime.utc(2026, 12, 15, 14, 5),
        ),
        ListeningEventRecord(
          userId: 'usr_a',
          trackId: 'trk_1',
          listenedSeconds: 300,
          playedAt: DateTime.utc(2026, 12, 15, 14, 15),
        ),
        ListeningEventRecord(
          userId: 'usr_a',
          trackId: 'trk_2',
          listenedSeconds: 600,
          playedAt: DateTime.utc(2026, 12, 13, 9, 30),
        ),
        // User A: older event (20 days ago -> included in month/all, excluded in week)
        ListeningEventRecord(
          userId: 'usr_a',
          trackId: 'trk_2',
          listenedSeconds: 600,
          playedAt: DateTime.utc(2026, 11, 25, 21, 0),
        ),
        // User B: private history that MUST NEVER leak into User A insights
        ListeningEventRecord(
          userId: 'usr_b',
          trackId: 'trk_secret_b',
          listenedSeconds: 3600,
          playedAt: DateTime.utc(2026, 12, 15, 11, 0),
        ),
      ],
      tracks: const <String, InsightsTrackMetadata>{
        'trk_1': InsightsTrackMetadata(
          trackId: 'trk_1',
          title: 'Midnight Resonance',
          artistId: 'art_1',
          artistName: 'Kaelen Vance',
          audioUrl: '/api/v1/media/m1/stream',
          durationSeconds: 300,
          genres: <String>['Synthwave', 'Electronic'],
          bpm: 124,
        ),
        'trk_2': InsightsTrackMetadata(
          trackId: 'trk_2',
          title: 'Ambient Horizon',
          artistId: 'art_2',
          artistName: 'Sable Synth',
          audioUrl: '/api/v1/media/m2/stream',
          durationSeconds: 600,
          genres: <String>['Ambient'],
          bpm: 92,
        ),
        'trk_secret_b': InsightsTrackMetadata(
          trackId: 'trk_secret_b',
          title: 'Private Track B',
          artistId: 'art_b',
          artistName: 'User B Artist',
          audioUrl: '/api/v1/media/mb/stream',
          durationSeconds: 3600,
          genres: <String>['Jazz'],
          bpm: 100,
        ),
      },
      artists: const <String, InsightsArtistMetadata>{
        'art_1': InsightsArtistMetadata(
          artistId: 'art_1',
          name: 'Kaelen Vance',
          imageUrl: 'https://cdn.example.com/art1.jpg',
        ),
        'art_2': InsightsArtistMetadata(artistId: 'art_2', name: 'Sable Synth'),
      },
      likedCounts: const <String, int>{'usr_a': 12, 'usr_b': 99},
      prompts: <String, List<InsightsPromptRecord>>{
        'usr_a': <InsightsPromptRecord>[
          InsightsPromptRecord(
            prompt: 'Deep analog synth night drive',
            createdAt: DateTime.utc(2026, 12, 14, 20, 0),
          ),
        ],
        'usr_b': <InsightsPromptRecord>[
          InsightsPromptRecord(
            prompt: 'Secret User B Prompt',
            createdAt: DateTime.utc(2026, 12, 14, 20, 0),
          ),
        ],
      },
    );

    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: _StubSessionRepository(),
    );
    final insightsRoutes = InsightsRoutes(
      sessionService: authSessionService,
      controller: InsightsController(
        InsightsService(repo, clock: () => fixedNow),
      ),
    );
    final registry = RouteRegistry(
      healthRoutes: HealthRoutes(HealthController(config: config)),
      insightsRouter: insightsRoutes.router,
    );
    handler = ApiRouter(
      config: config,
      routeRegistry: registry,
      logSink: (_) {},
    ).buildHandler();
  });

  group('/api/v1/insights', () {
    test('rejects unauthenticated requests with 401', () async {
      final res = await handler(
        Request('GET', Uri.parse('http://localhost:8080/api/v1/insights')),
      );
      expect(res.statusCode, 401);
    });

    test('validates period query parameter with 400', () async {
      final token = signToken('usr_a');
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/insights?period=decade'),
          headers: <String, String>{'authorization': 'Bearer $token'},
        ),
      );
      expect(res.statusCode, 400);
    });

    test('aggregates user-specific weekly insights accurately without cross-user leakage', () async {
      final tokenA = signToken('usr_a');
      final res = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/insights?period=week'),
          headers: <String, String>{'authorization': 'Bearer $tokenA'},
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
              as Map<String, dynamic>;

      // User A week: 300 + 300 + 600 = 1200 seconds = 20 minutes, 3 plays, 2 sessions
      expect(data['userId'], 'usr_a');
      expect(data['period'], 'week');
      expect(data['totalSeconds'], 1200);
      expect(data['totalMinutesListened'], 20);
      expect(data['totalPlays'], 3);
      expect(data['uniqueTracksCount'], 2);
      expect(data['sessionsCount'], 2);
      expect(data['activeDaysCount'], 2);
      expect(data['likedTracksCount'], 12);
      // Average BPM: (124 + 124 + 92) / 3 = 113
      expect(data['averageBpm'], 113);
      // Peak hour: 14 (600s) vs 9 (600s) -> both 600s, first hit is 9
      expect(data['peakHour'], anyOf(9, 14));
      expect((data['hourlyActivity'] as List<dynamic>).length, 24);
      expect((data['dailyActivity'] as List<dynamic>).length, 7);

      // Strictly isolated: User B's artist/genre/prompt never appear.
      final topArtistIds = (data['topArtistIds'] as List<dynamic>)
          .cast<String>();
      expect(topArtistIds, isNot(contains('art_b')));
      final topGenres = (data['topGenres'] as List<dynamic>).cast<String>();
      expect(topGenres, isNot(contains('Jazz')));
      final prompts = data['promptHighlights'] as List<dynamic>;
      expect(prompts.length, 1);
      expect(
        (prompts.first as Map<String, dynamic>)['label'],
        'Deep analog synth night drive',
      );

      // Snapshot persisted in listening_insights cache.
      expect(repo.savedSnapshots.containsKey('usr_a::week'), isTrue);
    });

    test(
      'includes older events in month/all windows and supports export',
      () async {
        final tokenA = signToken('usr_a');
        final monthRes = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/insights?period=month'),
            headers: <String, String>{'authorization': 'Bearer $tokenA'},
          ),
        );
        expect(monthRes.statusCode, 200);
        final monthData =
            (jsonDecode(await monthRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        // 300 + 300 + 600 + 600 = 1800s = 30 min, 4 plays
        expect(monthData['totalSeconds'], 1800);
        expect(monthData['totalPlays'], 4);

        final exportRes = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/insights/export?period=all',
            ),
            headers: <String, String>{'authorization': 'Bearer $tokenA'},
          ),
        );
        expect(exportRes.statusCode, 200);
        final exportData =
            (jsonDecode(await exportRes.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(exportData['exportVersion'], '1.0');
        expect(exportData['userId'], 'usr_a');
        expect(
          (exportData['insights'] as Map<String, dynamic>)['totalPlays'],
          4,
        );
      },
    );

    test(
      'returns clean empty state for user with zero listening history',
      () async {
        final tokenNew = signToken('usr_new');
        final res = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/insights?period=week'),
            headers: <String, String>{'authorization': 'Bearer $tokenNew'},
          ),
        );
        expect(res.statusCode, 200);
        final data =
            (jsonDecode(await res.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(data['totalPlays'], 0);
        expect(data['totalMinutesListened'], 0);
        expect(data['averageBpm'], isNull);
        expect(data['peakHour'], isNull);
        expect(data['topArtists'], isEmpty);
        expect(data['genreBreakdown'], isEmpty);
      },
    );
  });
}
