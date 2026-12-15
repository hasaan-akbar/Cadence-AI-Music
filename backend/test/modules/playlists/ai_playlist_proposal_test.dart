import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryProposalStore
    implements
        AiPlaylistProposalRepository,
        PlaylistsRepository,
        SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final List<ProposalCatalogTrack> catalog = <ProposalCatalogTrack>[];
  final Map<String, Set<String>> likedByUser = <String, Set<String>>{};
  final Map<String, PlaylistRecord> savedPlaylists = <String, PlaylistRecord>{};

  @override
  Future<List<ProposalCatalogTrack>> fetchCandidateTracks({
    required bool losslessOnly,
    required bool instrumentalOnly,
    required bool customStemsOnly,
    int limit = 120,
  }) async {
    return catalog
        .where((track) {
          if (losslessOnly && !track.isLossless) return false;
          if (instrumentalOnly && !track.isInstrumental) return false;
          if (customStemsOnly && !track.hasStems) return false;
          return true;
        })
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<Set<String>> fetchUserLikedTrackIds(String userId) async =>
      likedByUser[userId] ?? const <String>{};

  @override
  Future<List<PlaylistRecord>> fetchAccessiblePlaylists({
    String? userId,
  }) async => savedPlaylists.values.toList(growable: false);

  @override
  Future<PlaylistRecord?> findPlaylistById(String playlistId) async =>
      savedPlaylists[playlistId];

  @override
  Future<PlaylistRecord> createPlaylist(PlaylistRecord record) async {
    savedPlaylists[record.playlistId] = record;
    return record;
  }

  @override
  Future<PlaylistRecord> updatePlaylist(PlaylistRecord record) async {
    savedPlaylists[record.playlistId] = record;
    return record;
  }

  @override
  Future<bool> deletePlaylist({
    required String playlistId,
    required String ownerId,
  }) async {
    return savedPlaylists.remove(playlistId) != null;
  }

  @override
  Future<List<CatalogTrackRecord>> findTracksByIds(
    List<String> trackIds,
  ) async {
    return <CatalogTrackRecord>[
      for (final id in trackIds)
        for (final t in catalog)
          if (t.trackId == id)
            CatalogTrackRecord(
              trackId: t.trackId,
              title: t.title,
              artistId: t.artistId,
              artistName: t.artistName,
              audioUrl: t.audioUrl,
              artworkUrl: t.artworkUrl,
              durationSeconds: t.durationSeconds,
              genres: t.genres,
              bpm: t.bpm,
            ),
    ];
  }

  @override
  Future<CatalogTrackRecord?> findTrackById(String trackId) async => null;

  @override
  Future<Set<String>> findLikedTrackIds({
    required String userId,
    required List<String> trackIds,
  }) async => const <String>{};

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-ai-playlist-proposals';
  late _InMemoryProposalStore store;
  late String userAToken;
  late Handler handler;

  setUp(() {
    const security = SecurityConfig(
      jwtSecret: testSecret,
      accessTokenExpiry: '15m',
      refreshTokenExpiry: '30d',
      corsAllowedOrigins: <String>['*'],
    );
    const aiConfig = AiProviderConfig(
      provider: 'catalog_assistant',
      rateLimitPerMinute: 10,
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
      ai: aiConfig,
    );

    store = _InMemoryProposalStore();
    store.users['usr_a'] = const AuthUserRecord(
      userId: 'usr_a',
      email: 'alice@cadence.ai',
      displayName: 'Alice',
      role: 'listener',
      accountStatus: 'active',
    );
    store.sessions['ses_a'] = AuthSessionRecord(
      sessionId: 'ses_a',
      userId: 'usr_a',
      revoked: false,
      expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
    );
    store.likedByUser['usr_a'] = <String>{'trk_1'};

    store.catalog.addAll(const <ProposalCatalogTrack>[
      ProposalCatalogTrack(
        trackId: 'trk_1',
        title: 'Midnight Focus',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        durationSeconds: 240,
        genres: <String>['Synthwave', 'Ambient'],
        moods: <String>['Focus'],
        bpm: 95,
        isLossless: true,
        isInstrumental: true,
        hasStems: false,
      ),
      ProposalCatalogTrack(
        trackId: 'trk_2',
        title: 'Vector Horizon',
        artistId: 'art_2',
        artistName: 'Lyra Collective',
        durationSeconds: 210,
        genres: <String>['Synthwave'],
        moods: <String>['Focus'],
        bpm: 115,
        isLossless: true,
        isInstrumental: true,
        hasStems: true,
      ),
      ProposalCatalogTrack(
        trackId: 'trk_3',
        title: 'High Velocity Pulse',
        artistId: 'art_3',
        artistName: 'NeuroDyne',
        durationSeconds: 195,
        genres: <String>['Electronic'],
        moods: <String>['Workout', 'Energetic'],
        bpm: 142,
        isLossless: false,
        isInstrumental: false,
        hasStems: false,
      ),
    ]);

    final jwt = JwtTokenService(security);
    userAToken = jwt.issueAccessToken(
      userId: 'usr_a',
      sessionId: 'ses_a',
      role: 'listener',
    );

    final sessionService = AuthSessionService(
      tokenService: jwt,
      sessionRepository: store,
    );
    final playlistsService = PlaylistsService(store);
    final proposalService = AiPlaylistProposalService(
      repository: store,
      config: aiConfig,
    );
    final playlistsRoutes = PlaylistsRoutes(
      sessionService: sessionService,
      controller: PlaylistsController(
        service: playlistsService,
        sessionService: sessionService,
        proposalService: proposalService,
      ),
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
        playlistsRouter: playlistsRoutes.router,
      ),
    ).buildHandler();
  });

  test('rejects unauthenticated requests with 401', () async {
    final res = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/playlists/ai-proposals'),
        headers: <String, String>{'content-type': 'application/json'},
        body: jsonEncode(<String, dynamic>{
          'prompt': 'Late night coding synthwave',
          'mood': 'Focus',
        }),
      ),
    );
    expect(res.statusCode, 401);
  });

  test(
    'validates generation parameters and rejects invalid inputs with 400',
    () async {
      Future<Response> postBody(Map<String, dynamic> body) async {
        return handler(
          Request(
            'POST',
            Uri.parse('http://localhost/api/v1/playlists/ai-proposals'),
            headers: <String, String>{
              'authorization': 'Bearer $userAToken',
              'content-type': 'application/json',
            },
            body: jsonEncode(body),
          ),
        );
      }

      expect((await postBody(<String, dynamic>{'prompt': ''})).statusCode, 400);
      expect(
        (await postBody(<String, dynamic>{'prompt': 'ab'})).statusCode,
        400,
      );
      expect(
        (await postBody(<String, dynamic>{
          'prompt': 'Valid prompt',
          'mood': 'UnsupportedMood',
        })).statusCode,
        400,
      );
      expect(
        (await postBody(<String, dynamic>{
          'prompt': 'Valid prompt',
          'mood': 'Focus',
          'targetDurationMinutes': 5,
        })).statusCode,
        400,
      );
      expect(
        (await postBody(<String, dynamic>{
          'prompt': 'Valid prompt',
          'mood': 'Focus',
          'energyArc': 'zigzag',
        })).statusCode,
        400,
      );
      expect(
        (await postBody(<String, dynamic>{
          'prompt': 'Valid prompt',
          'mood': 'Focus',
          'noveltyRatio': 150,
        })).statusCode,
        400,
      );
      expect(
        (await postBody(<String, dynamic>{
          'prompt': 'Valid prompt',
          'mood': 'Focus',
          'secondaryMoods': <String>['InvalidMood'],
        })).statusCode,
        400,
      );
      expect(
        (await postBody(<String, dynamic>{
          'prompt': 'Valid prompt',
          'mood': 'Focus',
          'harmonicSaturation': 120,
        })).statusCode,
        400,
      );
      expect(
        (await postBody(<String, dynamic>{
          'prompt': 'Valid prompt',
          'mood': 'Focus',
          'spatialMode': 'surround_9_1',
        })).statusCode,
        400,
      );
      expect(
        (await postBody(<String, dynamic>{
          'prompt': 'Valid prompt',
          'mood': 'Focus',
          'atmosphereSpace': 'outer_space',
        })).statusCode,
        400,
      );
    },
  );

  test('generates catalogue-grounded proposal honoring filters & energy arc without auto-saving (BR-013)', () async {
    final res = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/playlists/ai-proposals'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'prompt': 'Late night synthwave coding session',
          'mood': 'Focus',
          'targetDurationMinutes': 30,
          'targetTrackCount': 8,
          'energyArc': 'rising',
          'noveltyRatio': 50,
          'losslessOnly': true,
          'instrumentalOnly': true,
          'includeLikedArtists': true,
        }),
      ),
    );

    expect(res.statusCode, 200);
    final data =
        (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(data['isProposal'], isTrue);
    expect(data['trackCount'], 2);
    expect(data['totalDurationSeconds'], 450);

    // Rising energy arc orders ascending by BPM (95 -> 115)
    final tracks = (data['tracks'] as List).cast<Map<String, dynamic>>();
    expect(tracks.first['id'], 'trk_1');
    expect(tracks.last['id'], 'trk_2');

    // Proposal must NOT be persisted in `playlists` until explicit user confirmation!
    expect(store.savedPlaylists, isEmpty);

    // Confirm saving the proposal via POST /api/v1/playlists computes real duration & persists owner-scoped AI playlist.
    final saveRes = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/playlists'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'name': data['title'],
          'description': data['description'],
          'visibility': 'private',
          'trackIds': data['generatedTrackIds'],
          'isAiGenerated': true,
        }),
      ),
    );
    expect(saveRes.statusCode, 201);
    final savedData =
        (jsonDecode(await saveRes.readAsString())
                as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(savedData['isAiGenerated'], isTrue);
    expect(savedData['totalDurationSeconds'], 450);
    expect(savedData['trackCount'], 2);
    expect(store.savedPlaylists.length, 1);
  });

  test('returns honest empty proposal without fabricating fake tracks when strict filters match zero tracks', () async {
    store.catalog.clear();
    final res = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/playlists/ai-proposals'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'prompt': 'Deep ambient synthwave',
          'mood': 'Focus',
          'losslessOnly': true,
          'customStemsOnly': true,
        }),
      ),
    );

    expect(res.statusCode, 200);
    final data =
        (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(data['tracks'], isEmpty);
    expect(data['generatedTrackIds'], isEmpty);
    expect(data['warnings'], isNotEmpty);
  });

  test('accepts and scores explicit mood blending and acoustic selection parameters (Screen 25 / US-12)', () async {
    final res = await handler(
      Request(
        'POST',
        Uri.parse('http://localhost/api/v1/playlists/ai-proposals'),
        headers: <String, String>{
          'authorization': 'Bearer $userAToken',
          'content-type': 'application/json',
        },
        body: jsonEncode(<String, dynamic>{
          'prompt': 'Midnight Sprint session blending Focus and Workout',
          'mood': 'Focus',
          'secondaryMoods': <String>['Workout', 'Energetic'],
          'targetBpm': 140,
          'harmonicSaturation': 82,
          'spatialMode': 'nearfield_studio',
          'atmosphereSpace': 'punchy_drum_room',
          'listeningContext': 'Midnight Sprint',
        }),
      ),
    );

    expect(res.statusCode, 200);
    final data =
        (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
            as Map<String, dynamic>;
    expect(data['mood'], 'Focus');
    expect(data['secondaryMoods'], <String>['Workout', 'Energetic']);

    final filters = data['appliedFilters'] as Map<String, dynamic>;
    expect(filters['targetBpm'], 140);
    expect(filters['harmonicSaturation'], 82);
    expect(filters['spatialMode'], 'nearfield_studio');
    expect(filters['atmosphereSpace'], 'punchy_drum_room');
    expect(filters['listeningContext'], 'Midnight Sprint');

    final tracks = (data['tracks'] as List).cast<Map<String, dynamic>>();
    expect(tracks, isNotEmpty);
    // High Velocity Pulse (142 BPM, Workout/Energetic/Electronic) aligns closest to 140 BPM target.
    expect(tracks.first['id'], 'trk_3');
  });

  test(
    'accepts and scores explicit mood blending and acoustic selection parameters (Screen 25 / US-12)',
    () async {
      final res = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost/api/v1/playlists/ai-proposals'),
          headers: <String, String>{
            'authorization': 'Bearer $userAToken',
            'content-type': 'application/json',
          },
          body: jsonEncode(<String, dynamic>{
            'prompt': 'Midnight Sprint session blending Focus and Workout',
            'mood': 'Focus',
            'secondaryMoods': <String>['Workout', 'Energetic'],
            'targetBpm': 140,
            'harmonicSaturation': 82,
            'spatialMode': 'nearfield_studio',
            'atmosphereSpace': 'punchy_drum_room',
            'listeningContext': 'Midnight Sprint',
          }),
        ),
      );

      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(data['mood'], 'Focus');
      expect(data['secondaryMoods'], <String>['Workout', 'Energetic']);

      final filters = data['appliedFilters'] as Map<String, dynamic>;
      expect(filters['targetBpm'], 140);
      expect(filters['harmonicSaturation'], 82);
      expect(filters['spatialMode'], 'nearfield_studio');
      expect(filters['atmosphereSpace'], 'punchy_drum_room');
      expect(filters['listeningContext'], 'Midnight Sprint');

      final tracks = (data['tracks'] as List).cast<Map<String, dynamic>>();
      expect(tracks, isNotEmpty);
      // High Velocity Pulse (142 BPM, Workout/Energetic/Electronic) aligns closest to 140 BPM target.
      expect(tracks.first['id'], 'trk_3');
    },
  );
}
