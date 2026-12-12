import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryPlaylistsStore
    implements PlaylistsRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, PlaylistRecord> playlists = <String, PlaylistRecord>{};
  final Map<String, CatalogTrackRecord> tracks = <String, CatalogTrackRecord>{};
  final Map<String, Set<String>> likedTracksByUser = <String, Set<String>>{};

  @override
  Future<List<PlaylistRecord>> fetchAccessiblePlaylists({
    String? userId,
  }) async {
    return playlists.values
        .where(
          (playlist) =>
              playlist.isPublic ||
              (userId != null &&
                  userId.isNotEmpty &&
                  playlist.ownerId == userId),
        )
        .toList(growable: false);
  }

  @override
  Future<PlaylistRecord?> findPlaylistById(String playlistId) async =>
      playlists[playlistId];

  @override
  Future<PlaylistRecord> createPlaylist(PlaylistRecord record) async {
    playlists[record.playlistId] = record;
    return record;
  }

  @override
  Future<PlaylistRecord> updatePlaylist(PlaylistRecord record) async {
    playlists[record.playlistId] = record;
    return record;
  }

  @override
  Future<bool> deletePlaylist({
    required String playlistId,
    required String ownerId,
  }) async {
    final existing = playlists[playlistId];
    if (existing == null || existing.ownerId != ownerId) return false;
    playlists.remove(playlistId);
    return true;
  }

  @override
  Future<List<CatalogTrackRecord>> findTracksByIds(
    List<String> trackIds,
  ) async {
    return <CatalogTrackRecord>[
      for (final id in trackIds)
        if (tracks.containsKey(id)) tracks[id]!,
    ];
  }

  @override
  Future<CatalogTrackRecord?> findTrackById(String trackId) async =>
      tracks[trackId];

  @override
  Future<Set<String>> findLikedTrackIds({
    required String userId,
    required List<String> trackIds,
  }) async {
    final liked = likedTracksByUser[userId] ?? const <String>{};
    return trackIds.where(liked.contains).toSet();
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-playlists-hub-module';
  late _InMemoryPlaylistsStore store;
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
    );

    store = _InMemoryPlaylistsStore();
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

    final now = DateTime.utc(2026, 5, 1, 12);
    store.playlists['pl_a_private'] = PlaylistRecord(
      playlistId: 'pl_a_private',
      ownerId: 'usr_a',
      name: 'Alice Private Focus',
      description: 'Personal deep work rotation.',
      visibility: 'private',
      trackIds: const <String>['trk_1', 'trk_2', 'trk_3'],
      totalDurationSeconds: 780,
      isAiGenerated: false,
      createdAt: now.subtract(const Duration(days: 5)),
      updatedAt: now.subtract(const Duration(hours: 2)),
    );
    store.playlists['pl_b_private'] = PlaylistRecord(
      playlistId: 'pl_b_private',
      ownerId: 'usr_b',
      name: 'Bob Secret Vault',
      description: 'Must never leak to guests or Alice.',
      visibility: 'private',
      trackIds: const <String>['trk_9'],
      totalDurationSeconds: 210,
      isAiGenerated: false,
      createdAt: now.subtract(const Duration(days: 2)),
      updatedAt: now.subtract(const Duration(minutes: 30)),
    );
    store.playlists['pl_curated_ai'] = PlaylistRecord(
      playlistId: 'pl_curated_ai',
      ownerId: 'cadence_editorial',
      name: 'Midnight Pulse',
      description: 'Nocturnal synthwave sequences curated by Cadence AI.',
      visibility: 'public',
      trackIds: const <String>['trk_1', 'trk_2', 'trk_4', 'trk_5', 'trk_6'],
      totalDurationSeconds: 1840,
      isAiGenerated: true,
      createdAt: now.subtract(const Duration(days: 10)),
      updatedAt: now.subtract(const Duration(hours: 1)),
    );
    store.playlists['pl_curated_editorial'] = PlaylistRecord(
      playlistId: 'pl_curated_editorial',
      ownerId: 'cadence_editorial',
      name: 'Analog Horizon',
      description: 'Warm tape-saturated ambient essentials.',
      visibility: 'public',
      trackIds: const <String>['trk_7', 'trk_8'],
      totalDurationSeconds: 610,
      isAiGenerated: false,
      createdAt: now.subtract(const Duration(days: 20)),
      updatedAt: now.subtract(const Duration(days: 1)),
    );

    store.tracks['trk_1'] = const CatalogTrackRecord(
      trackId: 'trk_1',
      title: 'Neon Rain Arpeggio',
      artistId: 'art_1',
      artistName: 'Kaelen Vance',
      albumId: 'alb_1',
      audioUrl: '/api/v1/media/trk_1/stream',
      durationSeconds: 240,
    );
    store.tracks['trk_2'] = const CatalogTrackRecord(
      trackId: 'trk_2',
      title: 'Midnight Resonance',
      artistId: 'art_1',
      artistName: 'Kaelen Vance',
      albumId: 'alb_1',
      audioUrl: '/api/v1/media/trk_2/stream',
      durationSeconds: 260,
    );
    store.tracks['trk_3'] = const CatalogTrackRecord(
      trackId: 'trk_3',
      title: 'Obsidian Echo',
      artistId: 'art_2',
      artistName: 'Sable Synth',
      audioUrl: '/api/v1/media/trk_3/stream',
      durationSeconds: 280,
    );
    store.tracks['trk_7'] = const CatalogTrackRecord(
      trackId: 'trk_7',
      title: 'Tape Drift',
      artistId: 'art_2',
      artistName: 'Sable Synth',
      audioUrl: '/api/v1/media/trk_7/stream',
      durationSeconds: 300,
    );
    store.tracks['trk_8'] = const CatalogTrackRecord(
      trackId: 'trk_8',
      title: 'Analog Dusk',
      artistId: 'art_2',
      artistName: 'Sable Synth',
      audioUrl: '/api/v1/media/trk_8/stream',
      durationSeconds: 310,
    );
    store.likedTracksByUser['usr_a'] = <String>{'trk_2'};

    final jwtService = JwtTokenService(security);
    userAToken = jwtService.issueAccessToken(
      userId: 'usr_a',
      sessionId: 'ses_a',
      role: 'listener',
    );
    userBToken = jwtService.issueAccessToken(
      userId: 'usr_b',
      sessionId: 'ses_b',
      role: 'listener',
    );

    final sessionService = AuthSessionService(
      tokenService: jwtService,
      sessionRepository: store,
    );
    final service = PlaylistsService(store);
    final routes = PlaylistsRoutes(
      sessionService: sessionService,
      controller: PlaylistsController(
        service: service,
        sessionService: sessionService,
      ),
    );

    final mongoConn = MongoConnection.fromConfig(config);
    final healthRoutes = HealthRoutes(
      HealthController(
        config: config,
        databaseHealthCheck: DatabaseHealthCheck(mongoConn),
      ),
    );
    final registry = RouteRegistry(
      healthRoutes: healthRoutes,
      playlistsRouter: routes.router,
    );
    handler = ApiRouter(config: config, routeRegistry: registry).buildHandler();
  });

  Future<Response> send(
    String method,
    String path, {
    String? bearerToken,
    Map<String, Object?>? body,
  }) {
    final headers = <String, String>{
      if (bearerToken != null) 'authorization': 'Bearer $bearerToken',
      if (body != null) 'content-type': 'application/json',
    };
    return Future<Response>.sync(
      () => handler(
        Request(
          method,
          Uri.parse('http://localhost$path'),
          headers: headers,
          body: body == null ? null : jsonEncode(body),
        ),
      ),
    );
  }

  group('GET /api/v1/playlists — visibility & ownership isolation', () {
    test(
      'guest receives only public playlists and never private ones',
      () async {
        final response = await send('GET', '/api/v1/playlists');
        expect(response.statusCode, 200);

        final json =
            jsonDecode(await response.readAsString()) as Map<String, dynamic>;
        final data = json['data'] as Map<String, dynamic>;
        expect(data['isAuthenticated'], isFalse);

        final playlists = (data['playlists'] as List)
            .cast<Map<String, dynamic>>();
        final ids = playlists.map((p) => p['id'] as String).toSet();
        expect(
          ids,
          containsAll(<String>['pl_curated_ai', 'pl_curated_editorial']),
        );
        expect(ids, isNot(contains('pl_a_private')));
        expect(ids, isNot(contains('pl_b_private')));

        final counts = data['counts'] as Map<String, dynamic>;
        expect(counts['all'], 2);
        expect(counts['owned'], 0);
        expect(counts['ai'], 1);
        expect(counts['curated'], 2);

        final featured = data['featured'] as Map<String, dynamic>;
        expect(featured['id'], 'pl_curated_ai');
      },
    );

    test('authenticated User A receives own private + public playlists and never User B private', () async {
      final response = await send(
        'GET',
        '/api/v1/playlists',
        bearerToken: userAToken,
      );
      expect(response.statusCode, 200);

      final json =
          jsonDecode(await response.readAsString()) as Map<String, dynamic>;
      final data = json['data'] as Map<String, dynamic>;
      expect(data['isAuthenticated'], isTrue);

      final playlists = (data['playlists'] as List)
          .cast<Map<String, dynamic>>();
      final ids = playlists.map((p) => p['id'] as String).toSet();
      expect(
        ids,
        containsAll(<String>[
          'pl_a_private',
          'pl_curated_ai',
          'pl_curated_editorial',
        ]),
      );
      expect(ids, isNot(contains('pl_b_private')));

      final ownedItem = playlists.firstWhere((p) => p['id'] == 'pl_a_private');
      expect(ownedItem['isOwned'], isTrue);
      expect(ownedItem['visibility'], 'private');

      final curatedItem = playlists.firstWhere(
        (p) => p['id'] == 'pl_curated_ai',
      );
      expect(curatedItem['isOwned'], isFalse);

      final counts = data['counts'] as Map<String, dynamic>;
      expect(counts['all'], 3);
      expect(counts['owned'], 1);
      expect(counts['ai'], 1);
      expect(counts['curated'], 2);
    });

    test('invalid Bearer token is rejected with HTTP 401', () async {
      final response = await send(
        'GET',
        '/api/v1/playlists',
        bearerToken: 'invalid.jwt.token',
      );
      expect(response.statusCode, 401);
    });
  });

  group('GET /api/v1/playlists — filtering, sorting, and search', () {
    test('filter=owned returns only User A playlists', () async {
      final response = await send(
        'GET',
        '/api/v1/playlists?filter=owned',
        bearerToken: userAToken,
      );
      expect(response.statusCode, 200);
      final data =
          (jsonDecode(await response.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      final playlists = (data['playlists'] as List)
          .cast<Map<String, dynamic>>();
      expect(playlists.length, 1);
      expect(playlists.first['id'], 'pl_a_private');
    });

    test(
      'sort=alphabetical and sort=most_tracks order results accurately',
      () async {
        final alphaResponse = await send(
          'GET',
          '/api/v1/playlists?sort=alphabetical',
          bearerToken: userAToken,
        );
        expect(alphaResponse.statusCode, 200);
        final alphaList =
            (((jsonDecode(await alphaResponse.readAsString())
                            as Map<String, dynamic>)['data']
                        as Map<String, dynamic>)['playlists']
                    as List)
                .cast<Map<String, dynamic>>();
        expect(alphaList.map((p) => p['title']).toList(), <String>[
          'Alice Private Focus',
          'Analog Horizon',
          'Midnight Pulse',
        ]);

        final tracksResponse = await send(
          'GET',
          '/api/v1/playlists?sort=most_tracks',
          bearerToken: userAToken,
        );
        expect(tracksResponse.statusCode, 200);
        final tracksList =
            (((jsonDecode(await tracksResponse.readAsString())
                            as Map<String, dynamic>)['data']
                        as Map<String, dynamic>)['playlists']
                    as List)
                .cast<Map<String, dynamic>>();
        expect(tracksList.map((p) => p['id']).toList(), <String>[
          'pl_curated_ai',
          'pl_a_private',
          'pl_curated_editorial',
        ]);
      },
    );

    test(
      'search query matches name and description; invalid params return 400',
      () async {
        final searchResponse = await send(
          'GET',
          '/api/v1/playlists?q=synthwave',
        );
        expect(searchResponse.statusCode, 200);
        final list =
            (((jsonDecode(await searchResponse.readAsString())
                            as Map<String, dynamic>)['data']
                        as Map<String, dynamic>)['playlists']
                    as List)
                .cast<Map<String, dynamic>>();
        expect(list.length, 1);
        expect(list.first['id'], 'pl_curated_ai');

        final invalidFilter = await send(
          'GET',
          '/api/v1/playlists?filter=bogus',
        );
        expect(invalidFilter.statusCode, 400);

        final invalidSort = await send('GET', '/api/v1/playlists?sort=bogus');
        expect(invalidSort.statusCode, 400);
      },
    );
  });

  group('POST & DELETE /api/v1/playlists — owner-scoped mutations', () {
    test(
      'POST creates an owned playlist (201) and rejects guests (401)',
      () async {
        final guestResp = await send(
          'POST',
          '/api/v1/playlists',
          body: <String, Object?>{'name': 'Unauthorized Mix'},
        );
        expect(guestResp.statusCode, 401);

        final invalidResp = await send(
          'POST',
          '/api/v1/playlists',
          bearerToken: userAToken,
          body: <String, Object?>{'name': '   '},
        );
        expect(invalidResp.statusCode, 400);

        final createdResp = await send(
          'POST',
          '/api/v1/playlists',
          bearerToken: userAToken,
          body: <String, Object?>{
            'name': 'Late Night Coding',
            'description': 'Ambient electronics for focus.',
            'visibility': 'private',
            'trackIds': <String>['trk_1', 'trk_2'],
          },
        );
        expect(createdResp.statusCode, 201);
        final data =
            (jsonDecode(await createdResp.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(data['title'], 'Late Night Coding');
        expect(data['ownerId'], 'usr_a');
        expect(data['isOwned'], isTrue);
        expect(data['visibility'], 'private');
        expect(data['trackCount'], 2);
        expect(store.playlists.containsKey(data['id']), isTrue);
      },
    );

    test('DELETE enforces strict ownership: 401 guest, 403 non-owner, 404 missing, 200 owner', () async {
      final guestResp = await send('DELETE', '/api/v1/playlists/pl_a_private');
      expect(guestResp.statusCode, 401);

      final forbiddenResp = await send(
        'DELETE',
        '/api/v1/playlists/pl_a_private',
        bearerToken: userBToken,
      );
      expect(forbiddenResp.statusCode, 403);
      expect(store.playlists.containsKey('pl_a_private'), isTrue);

      final missingResp = await send(
        'DELETE',
        '/api/v1/playlists/pl_does_not_exist',
        bearerToken: userAToken,
      );
      expect(missingResp.statusCode, 404);

      final deleteResp = await send(
        'DELETE',
        '/api/v1/playlists/pl_a_private',
        bearerToken: userAToken,
      );
      expect(deleteResp.statusCode, 200);
      expect(store.playlists.containsKey('pl_a_private'), isFalse);
    });
  });

  group('GET/PATCH/Tracks /api/v1/playlists/<id> — Playlist Details', () {
    test('GET enforces visibility: public open to guests, private 401 guest / 403 non-owner / 200 owner with ordered tracks & likes', () async {
      final guestPublic = await send(
        'GET',
        '/api/v1/playlists/pl_curated_editorial',
      );
      expect(guestPublic.statusCode, 200);
      final pubData =
          (jsonDecode(await guestPublic.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(pubData['canEdit'], isFalse);
      final pubTracks = (pubData['tracks'] as List)
          .cast<Map<String, dynamic>>();
      expect(pubTracks.map((t) => t['id']).toList(), <String>[
        'trk_7',
        'trk_8',
      ]);
      expect(pubData['totalDurationSeconds'], 610);

      final guestPrivate = await send('GET', '/api/v1/playlists/pl_a_private');
      expect(guestPrivate.statusCode, 401);

      final otherUserPrivate = await send(
        'GET',
        '/api/v1/playlists/pl_a_private',
        bearerToken: userBToken,
      );
      expect(otherUserPrivate.statusCode, 403);

      final ownerPrivate = await send(
        'GET',
        '/api/v1/playlists/pl_a_private',
        bearerToken: userAToken,
      );
      expect(ownerPrivate.statusCode, 200);
      final ownData =
          (jsonDecode(await ownerPrivate.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(ownData['canEdit'], isTrue);
      final ownTracks = (ownData['tracks'] as List)
          .cast<Map<String, dynamic>>();
      expect(ownTracks.map((t) => t['id']).toList(), <String>[
        'trk_1',
        'trk_2',
        'trk_3',
      ]);
      expect(ownTracks[0]['isLiked'], isFalse);
      expect(ownTracks[1]['isLiked'], isTrue);

      final missing = await send('GET', '/api/v1/playlists/pl_unknown');
      expect(missing.statusCode, 404);
    });

    test('PATCH edits metadata & reorders tracks for owner only (403 non-owner, 400 empty)', () async {
      final nonOwner = await send(
        'PATCH',
        '/api/v1/playlists/pl_a_private',
        bearerToken: userBToken,
        body: <String, Object?>{'name': 'Hijacked'},
      );
      expect(nonOwner.statusCode, 403);

      final emptyPatch = await send(
        'PATCH',
        '/api/v1/playlists/pl_a_private',
        bearerToken: userAToken,
        body: <String, Object?>{},
      );
      expect(emptyPatch.statusCode, 400);

      final updated = await send(
        'PATCH',
        '/api/v1/playlists/pl_a_private',
        bearerToken: userAToken,
        body: <String, Object?>{
          'name': 'Alice Studio Sessions',
          'description': 'Refined order for deep work.',
          'visibility': 'public',
          'trackIds': <String>['trk_3', 'trk_1', 'trk_2'],
        },
      );
      expect(updated.statusCode, 200);
      final data =
          (jsonDecode(await updated.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      final playlist = data['playlist'] as Map<String, dynamic>;
      expect(playlist['title'], 'Alice Studio Sessions');
      expect(playlist['visibility'], 'public');
      final tracks = (data['tracks'] as List).cast<Map<String, dynamic>>();
      expect(tracks.map((t) => t['id']).toList(), <String>[
        'trk_3',
        'trk_1',
        'trk_2',
      ]);
    });

    test('POST & DELETE tracks enforce ownership, validate catalog tracks, and recalculate duration', () async {
      final nonOwnerAdd = await send(
        'POST',
        '/api/v1/playlists/pl_a_private/tracks',
        bearerToken: userBToken,
        body: <String, Object?>{'trackId': 'trk_7'},
      );
      expect(nonOwnerAdd.statusCode, 403);

      final missingTrack = await send(
        'POST',
        '/api/v1/playlists/pl_a_private/tracks',
        bearerToken: userAToken,
        body: <String, Object?>{'trackId': 'trk_does_not_exist'},
      );
      expect(missingTrack.statusCode, 404);

      final added = await send(
        'POST',
        '/api/v1/playlists/pl_a_private/tracks',
        bearerToken: userAToken,
        body: <String, Object?>{'trackId': 'trk_7'},
      );
      expect(added.statusCode, 200);
      final addedData =
          (jsonDecode(await added.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(
        (addedData['tracks'] as List)
            .cast<Map<String, dynamic>>()
            .map((t) => t['id'])
            .toList(),
        <String>['trk_1', 'trk_2', 'trk_3', 'trk_7'],
      );
      expect(addedData['totalDurationSeconds'], 240 + 260 + 280 + 300);

      final nonOwnerRemove = await send(
        'DELETE',
        '/api/v1/playlists/pl_a_private/tracks/trk_2',
        bearerToken: userBToken,
      );
      expect(nonOwnerRemove.statusCode, 403);

      final removed = await send(
        'DELETE',
        '/api/v1/playlists/pl_a_private/tracks/trk_2',
        bearerToken: userAToken,
      );
      expect(removed.statusCode, 200);
      final removedData =
          (jsonDecode(await removed.readAsString())
                  as Map<String, dynamic>)['data']
              as Map<String, dynamic>;
      expect(
        (removedData['tracks'] as List)
            .cast<Map<String, dynamic>>()
            .map((t) => t['id'])
            .toList(),
        <String>['trk_1', 'trk_3', 'trk_7'],
      );
      expect(removedData['totalDurationSeconds'], 240 + 280 + 300);
    });
  });

  group('GET/PATCH/Tracks /api/v1/playlists/<id> — Playlist Details', () {
    test(
      'GET enforces visibility: public open to guests, private 401 guest / 403 non-owner / 200 owner with ordered tracks & likes',
      () async {
        final guestPublic = await send(
          'GET',
          '/api/v1/playlists/pl_curated_editorial',
        );
        expect(guestPublic.statusCode, 200);
        final pubData =
            (jsonDecode(await guestPublic.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(pubData['canEdit'], isFalse);
        final pubTracks = (pubData['tracks'] as List)
            .cast<Map<String, dynamic>>();
        expect(pubTracks.map((t) => t['id']).toList(), <String>[
          'trk_7',
          'trk_8',
        ]);
        expect(pubData['totalDurationSeconds'], 610);

        final guestPrivate = await send(
          'GET',
          '/api/v1/playlists/pl_a_private',
        );
        expect(guestPrivate.statusCode, 401);

        final otherUserPrivate = await send(
          'GET',
          '/api/v1/playlists/pl_a_private',
          bearerToken: userBToken,
        );
        expect(otherUserPrivate.statusCode, 403);

        final ownerPrivate = await send(
          'GET',
          '/api/v1/playlists/pl_a_private',
          bearerToken: userAToken,
        );
        expect(ownerPrivate.statusCode, 200);
        final ownData =
            (jsonDecode(await ownerPrivate.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(ownData['canEdit'], isTrue);
        final ownTracks = (ownData['tracks'] as List)
            .cast<Map<String, dynamic>>();
        expect(ownTracks.map((t) => t['id']).toList(), <String>[
          'trk_1',
          'trk_2',
          'trk_3',
        ]);
        expect(ownTracks[0]['isLiked'], isFalse);
        expect(ownTracks[1]['isLiked'], isTrue);

        final missing = await send('GET', '/api/v1/playlists/pl_unknown');
        expect(missing.statusCode, 404);
      },
    );

    test(
      'PATCH edits metadata & reorders tracks for owner only (403 non-owner, 400 empty)',
      () async {
        final nonOwner = await send(
          'PATCH',
          '/api/v1/playlists/pl_a_private',
          bearerToken: userBToken,
          body: <String, Object?>{'name': 'Hijacked'},
        );
        expect(nonOwner.statusCode, 403);

        final emptyPatch = await send(
          'PATCH',
          '/api/v1/playlists/pl_a_private',
          bearerToken: userAToken,
          body: <String, Object?>{},
        );
        expect(emptyPatch.statusCode, 400);

        final updated = await send(
          'PATCH',
          '/api/v1/playlists/pl_a_private',
          bearerToken: userAToken,
          body: <String, Object?>{
            'name': 'Alice Studio Sessions',
            'description': 'Refined order for deep work.',
            'visibility': 'public',
            'trackIds': <String>['trk_3', 'trk_1', 'trk_2'],
          },
        );
        expect(updated.statusCode, 200);
        final data =
            (jsonDecode(await updated.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        final playlist = data['playlist'] as Map<String, dynamic>;
        expect(playlist['title'], 'Alice Studio Sessions');
        expect(playlist['visibility'], 'public');
        final tracks = (data['tracks'] as List).cast<Map<String, dynamic>>();
        expect(tracks.map((t) => t['id']).toList(), <String>[
          'trk_3',
          'trk_1',
          'trk_2',
        ]);
      },
    );

    test(
      'POST & DELETE tracks enforce ownership, validate catalog tracks, and recalculate duration',
      () async {
        final nonOwnerAdd = await send(
          'POST',
          '/api/v1/playlists/pl_a_private/tracks',
          bearerToken: userBToken,
          body: <String, Object?>{'trackId': 'trk_7'},
        );
        expect(nonOwnerAdd.statusCode, 403);

        final missingTrack = await send(
          'POST',
          '/api/v1/playlists/pl_a_private/tracks',
          bearerToken: userAToken,
          body: <String, Object?>{'trackId': 'trk_does_not_exist'},
        );
        expect(missingTrack.statusCode, 404);

        final added = await send(
          'POST',
          '/api/v1/playlists/pl_a_private/tracks',
          bearerToken: userAToken,
          body: <String, Object?>{'trackId': 'trk_7'},
        );
        expect(added.statusCode, 200);
        final addedData =
            (jsonDecode(await added.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(
          (addedData['tracks'] as List)
              .cast<Map<String, dynamic>>()
              .map((t) => t['id'])
              .toList(),
          <String>['trk_1', 'trk_2', 'trk_3', 'trk_7'],
        );
        expect(addedData['totalDurationSeconds'], 240 + 260 + 280 + 300);

        final nonOwnerRemove = await send(
          'DELETE',
          '/api/v1/playlists/pl_a_private/tracks/trk_2',
          bearerToken: userBToken,
        );
        expect(nonOwnerRemove.statusCode, 403);

        final removed = await send(
          'DELETE',
          '/api/v1/playlists/pl_a_private/tracks/trk_2',
          bearerToken: userAToken,
        );
        expect(removed.statusCode, 200);
        final removedData =
            (jsonDecode(await removed.readAsString())
                    as Map<String, dynamic>)['data']
                as Map<String, dynamic>;
        expect(
          (removedData['tracks'] as List)
              .cast<Map<String, dynamic>>()
              .map((t) => t['id'])
              .toList(),
          <String>['trk_1', 'trk_3', 'trk_7'],
        );
        expect(removedData['totalDurationSeconds'], 240 + 280 + 300);
      },
    );
  });
}
