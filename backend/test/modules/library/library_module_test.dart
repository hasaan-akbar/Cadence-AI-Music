import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryLibraryStore implements LibraryRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final List<LibraryPlaylistRecord> playlists = <LibraryPlaylistRecord>[];
  final Map<String, CatalogTrackRecord> tracks = <String, CatalogTrackRecord>{};
  final Map<String, Map<String, dynamic>> albums =
      <String, Map<String, dynamic>>{};
  final Map<String, Map<String, dynamic>> artists =
      <String, Map<String, dynamic>>{};

  final Map<String, List<({String trackId, DateTime likedAt})>> likesByUser =
      <String, List<({String trackId, DateTime likedAt})>>{};
  final Map<String, List<({String albumId, DateTime savedAt})>>
  savedAlbumsByUser = <String, List<({String albumId, DateTime savedAt})>>{};
  final Map<String, List<({String artistId, DateTime followedAt})>>
  followedArtistsByUser =
      <String, List<({String artistId, DateTime followedAt})>>{};
  final Map<String, List<({String trackId, DateTime playedAt})>> historyByUser =
      <String, List<({String trackId, DateTime playedAt})>>{};

  @override
  Future<List<LibraryPlaylistRecord>> fetchOwnedPlaylists(String userId) async {
    return playlists.where((p) => p.ownerId == userId).toList(growable: false);
  }

  @override
  Future<List<LibraryLikedTrackRecord>> fetchLikedTracks(String userId) async {
    final entries = likesByUser[userId] ?? const [];
    return <LibraryLikedTrackRecord>[
      for (final e in entries)
        if (tracks.containsKey(e.trackId))
          LibraryLikedTrackRecord(
            track: tracks[e.trackId]!,
            likedAt: e.likedAt,
          ),
    ];
  }

  @override
  Future<List<LibrarySavedAlbumRecord>> fetchSavedAlbums(String userId) async {
    final entries = savedAlbumsByUser[userId] ?? const [];
    return <LibrarySavedAlbumRecord>[
      for (final e in entries)
        if (albums.containsKey(e.albumId))
          LibrarySavedAlbumRecord.fromDocument(
            albums[e.albumId]!,
            savedAt: e.savedAt,
          ),
    ];
  }

  @override
  Future<List<LibraryFollowedArtistRecord>> fetchFollowedArtists(
    String userId,
  ) async {
    final entries = followedArtistsByUser[userId] ?? const [];
    return <LibraryFollowedArtistRecord>[
      for (final e in entries)
        if (artists.containsKey(e.artistId))
          LibraryFollowedArtistRecord.fromDocument(
            artists[e.artistId]!,
            followedAt: e.followedAt,
          ),
    ];
  }

  @override
  Future<List<LibraryRecentTrackRecord>> fetchRecentActivity(
    String userId, {
    int limit = 20,
  }) async {
    final entries = historyByUser[userId] ?? const [];
    final likedIds = (likesByUser[userId] ?? const [])
        .map((e) => e.trackId)
        .toSet();
    return <LibraryRecentTrackRecord>[
      for (final e in entries.take(limit))
        if (tracks.containsKey(e.trackId))
          LibraryRecentTrackRecord(
            track: tracks[e.trackId]!,
            playedAt: e.playedAt,
            listenedSeconds: 95,
            isLiked: likedIds.contains(e.trackId),
          ),
    ];
  }

  @override
  Future<bool> trackExists(String trackId) async => tracks.containsKey(trackId);

  @override
  Future<bool> addLikedTrack({
    required String userId,
    required String trackId,
  }) async {
    final list = likesByUser.putIfAbsent(userId, () => []);
    if (list.any((e) => e.trackId == trackId)) {
      return false;
    }
    list.insert(0, (trackId: trackId, likedAt: DateTime.now().toUtc()));
    return true;
  }

  @override
  Future<bool> removeLikedTrack({
    required String userId,
    required String trackId,
  }) async {
    final list = likesByUser[userId];
    if (list == null) return false;
    final before = list.length;
    list.removeWhere((e) => e.trackId == trackId);
    return list.length < before;
  }

  @override
  Future<bool> albumExists(String albumId) async => albums.containsKey(albumId);

  @override
  Future<bool> saveAlbum({
    required String userId,
    required String albumId,
  }) async {
    final list = savedAlbumsByUser.putIfAbsent(userId, () => []);
    if (list.any((e) => e.albumId == albumId)) {
      return false;
    }
    list.insert(0, (albumId: albumId, savedAt: DateTime.now().toUtc()));
    return true;
  }

  @override
  Future<bool> removeSavedAlbum({
    required String userId,
    required String albumId,
  }) async {
    final list = savedAlbumsByUser[userId];
    if (list == null) return false;
    final before = list.length;
    list.removeWhere((e) => e.albumId == albumId);
    return list.length < before;
  }

  @override
  Future<bool> toggleSavedAlbum({
    required String userId,
    required String albumId,
  }) async {
    final list = savedAlbumsByUser.putIfAbsent(userId, () => []);
    final idx = list.indexWhere((e) => e.albumId == albumId);
    if (idx >= 0) {
      list.removeAt(idx);
      return false;
    }
    list.insert(0, (albumId: albumId, savedAt: DateTime.now().toUtc()));
    return true;
  }

  @override
  Future<bool> artistExists(String artistId) async =>
      artists.containsKey(artistId);

  @override
  Future<bool> toggleFollowedArtist({
    required String userId,
    required String artistId,
  }) async {
    final list = followedArtistsByUser.putIfAbsent(userId, () => []);
    final idx = list.indexWhere((e) => e.artistId == artistId);
    if (idx >= 0) {
      list.removeAt(idx);
      return false;
    }
    list.insert(0, (artistId: artistId, followedAt: DateTime.now().toUtc()));
    return true;
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-library-module-tests';
  late _InMemoryLibraryStore store;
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

    store = _InMemoryLibraryStore();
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

    store.tracks['trk_1'] = const CatalogTrackRecord(
      trackId: 'trk_1',
      title: 'Zeta Drift',
      artistId: 'art_1',
      artistName: 'Kaelen Vance',
      audioUrl: '/api/v1/media/trk_1/stream',
      durationSeconds: 210,
      genres: <String>['Synthwave'],
      bpm: 120,
      isAiSynthesized: true,
    );
    store.tracks['trk_2'] = const CatalogTrackRecord(
      trackId: 'trk_2',
      title: 'Analog Rain',
      artistId: 'art_2',
      artistName: 'Static Reverie',
      audioUrl: '/api/v1/media/trk_2/stream',
      durationSeconds: 185,
      genres: <String>['Tape Lo-Fi'],
      bpm: 84,
      isAiSynthesized: false,
    );
    store.tracks['trk_3'] = const CatalogTrackRecord(
      trackId: 'trk_3',
      title: 'Obsidian Echo',
      artistId: 'art_3',
      artistName: 'Aura Pulse',
      audioUrl: '/api/v1/media/trk_3/stream',
      durationSeconds: 260,
      genres: <String>['Synthwave', 'Ambient'],
      bpm: 112,
      isAiSynthesized: true,
    );

    store.albums['alb_1'] = <String, dynamic>{
      'albumId': 'alb_1',
      'title': 'Midnight Horizon',
      'artistId': 'art_1',
      'artistName': 'Kaelen Vance',
      'artworkUrl': '/api/v1/media/alb_1/cover',
      'releaseYear': 2026,
      'genres': <String>['Synthwave'],
      'trackIds': <String>['trk_1', 'trk_2'],
    };
    store.albums['alb_2'] = <String, dynamic>{
      'albumId': 'alb_2',
      'title': 'Analog Drift',
      'artistId': 'art_2',
      'artistName': 'Static Reverie',
      'artworkUrl': '/api/v1/media/alb_2/cover',
      'releaseYear': 2024,
      'genres': <String>['Tape Lo-Fi'],
      'trackIds': <String>['trk_2', 'trk_3', 'trk_1'],
    };
    store.artists['art_1'] = <String, dynamic>{
      'artistId': 'art_1',
      'name': 'Kaelen Vance',
      'genres': <String>['Synthwave'],
    };

    // User A private library records
    store.playlists.addAll(<LibraryPlaylistRecord>[
      LibraryPlaylistRecord(
        playlistId: 'pl_a1',
        ownerId: 'usr_a',
        name: 'Zero Gravity Mix',
        trackIds: const <String>['trk_1'],
        isAiGenerated: true,
        updatedAt: DateTime.utc(2026, 12, 9),
      ),
      LibraryPlaylistRecord(
        playlistId: 'pl_a2',
        ownerId: 'usr_a',
        name: 'Ambient Focus',
        trackIds: const <String>['trk_1', 'trk_2', 'trk_3'],
        isAiGenerated: false,
        updatedAt: DateTime.utc(2026, 12, 8),
      ),
      // User B private playlist (MUST NEVER leak to User A!)
      LibraryPlaylistRecord(
        playlistId: 'pl_b_secret',
        ownerId: 'usr_b',
        name: 'Bob Secret Vault',
        trackIds: const <String>['trk_2'],
        updatedAt: DateTime.utc(2026, 12, 10),
      ),
    ]);

    store.likesByUser['usr_a'] = [
      (trackId: 'trk_1', likedAt: DateTime.utc(2026, 12, 9)),
      (trackId: 'trk_2', likedAt: DateTime.utc(2026, 12, 10)),
    ];
    store.likesByUser['usr_b'] = [
      (trackId: 'trk_2', likedAt: DateTime.utc(2026, 12, 10)),
    ];
    store.savedAlbumsByUser['usr_a'] = [
      (albumId: 'alb_1', savedAt: DateTime.utc(2026, 12, 10)),
    ];
    store.followedArtistsByUser['usr_a'] = [
      (artistId: 'art_1', followedAt: DateTime.utc(2026, 12, 10)),
    ];
    store.historyByUser['usr_a'] = [
      (trackId: 'trk_1', playedAt: DateTime.utc(2026, 12, 10)),
    ];

    final jwtService = JwtTokenService(security);
    userAToken = jwtService.issueAccessToken(
      userId: 'usr_a',
      sessionId: 'ses_a',
      role: 'listener',
      expiresIn: const Duration(minutes: 15),
    );
    userBToken = jwtService.issueAccessToken(
      userId: 'usr_b',
      sessionId: 'ses_b',
      role: 'listener',
      expiresIn: const Duration(minutes: 15),
    );

    final sessionService = AuthSessionService(
      tokenService: jwtService,
      sessionRepository: store,
    );
    final libraryRoutes = LibraryRoutes(
      sessionService: sessionService,
      controller: LibraryController(LibraryService(store)),
    );

    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        libraryRouter: libraryRoutes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  group('/api/v1/library endpoints', () {
    test('rejects unauthenticated requests with 401 (SRS BR-001)', () async {
      final res = await handler(
        Request('GET', Uri.parse('http://localhost:8080/api/v1/library')),
      );
      expect(res.statusCode, 401);
    });

    test('isolates private library records strictly by authenticated user (SRS BR-002)', () async {
      final resA = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(resA.statusCode, 200);
      final dataA =
          (jsonDecode(await resA.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;

      final countsA = dataA['counts'] as Map<String, Object?>;
      expect(countsA['playlists'], 2);
      expect(countsA['likedTracks'], 2);
      expect(countsA['aiSyntheses'], 2);
      expect(countsA['savedAlbums'], 1);
      expect(countsA['followedArtists'], 1);
      expect(countsA['recentActivity'], 1);

      final playlistsA = (dataA['playlists'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(playlistsA.any((p) => p['id'] == 'pl_b_secret'), isFalse);

      // User B sees only their own playlist and zero of User A's records.
      final resB = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(resB.statusCode, 200);
      final dataB =
          (jsonDecode(await resB.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      final countsB = dataB['counts'] as Map<String, Object?>;
      expect(countsB['playlists'], 1);
      expect(countsB['savedAlbums'], 0);
      expect(countsB['followedArtists'], 0);
      final playlistsB = (dataB['playlists'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(playlistsB.single['id'], 'pl_b_secret');
    });

    test('supports tabs, sorting (alphabetical & most_tracks), and search filtering', () async {
      final alphaRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/library?tab=playlists&sort=alphabetical',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(alphaRes.statusCode, 200);
      final alphaItems =
          ((jsonDecode(await alphaRes.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['items']
              as List<Object?>;
      expect(
        (alphaItems.first as Map<String, Object?>)['title'],
        'Ambient Focus',
      );

      final mostTracksRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/library?tab=playlists&sort=most_tracks',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(mostTracksRes.statusCode, 200);
      final mostItems =
          ((jsonDecode(await mostTracksRes.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['items']
              as List<Object?>;
      expect((mostItems.first as Map<String, Object?>)['id'], 'pl_a2');

      final searchRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library?tab=liked&q=Analog'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(searchRes.statusCode, 200);
      final searchItems =
          ((jsonDecode(await searchRes.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['items']
              as List<Object?>;
      expect(searchItems, hasLength(1));
      expect((searchItems.first as Map<String, Object?>)['id'], 'trk_2');

      // Downloaded tab returns empty list honestly when no offline downloads exist.
      final downloadsRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library?tab=downloads'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(downloadsRes.statusCode, 200);
      final downloadsData =
          (jsonDecode(await downloadsRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(downloadsData['activeTab'], 'downloads');
      expect(downloadsData['items'], isEmpty);
    });

    test('toggles saved albums and followed artists for authenticated user and rejects unknown IDs with 404', () async {
      final unsaveAlbum = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/library/albums/alb_1/save'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(unsaveAlbum.statusCode, 200);
      expect(
        ((jsonDecode(await unsaveAlbum.readAsString())
                as Map<String, Object?>)['data']
            as Map<String, Object?>)['isSaved'],
        isFalse,
      );

      final unfollowArtist = await handler(
        Request(
          'POST',
          Uri.parse(
            'http://localhost:8080/api/v1/library/artists/art_1/follow',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(unfollowArtist.statusCode, 200);
      expect(
        ((jsonDecode(await unfollowArtist.readAsString())
                as Map<String, Object?>)['data']
            as Map<String, Object?>)['isFollowed'],
        isFalse,
      );

      final missingAlbum = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/library/albums/missing/save'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(missingAlbum.statusCode, 404);
    });
  });

  group('/api/v1/library/liked endpoints', () {
    test('rejects unauthenticated GET, POST, and DELETE requests with 401 (SRS BR-001)', () async {
      final getRes = await handler(
        Request('GET', Uri.parse('http://localhost:8080/api/v1/library/liked')),
      );
      final postRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/library/liked/trk_1'),
        ),
      );
      final delRes = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/library/liked/trk_1'),
        ),
      );
      expect(getRes.statusCode, 401);
      expect(postRes.statusCode, 401);
      expect(delRes.statusCode, 401);
    });

    test('returns user-isolated liked tracks with real duration, AI count, and genre aggregates', () async {
      final resA = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library/liked'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(resA.statusCode, 200);
      final dataA =
          (jsonDecode(await resA.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dataA['totalCount'], 2);
      expect(dataA['totalDurationSeconds'], 395);
      expect(dataA['aiCount'], 1);
      expect(
        dataA['availableGenres'],
        containsAll(['Synthwave', 'Tape Lo-Fi']),
      );
      final tracksA = (dataA['tracks'] as List<Object?>)
          .cast<Map<String, Object?>>();
      // Default sort is recent: trk_2 (Dec 10) before trk_1 (Dec 9).
      expect(tracksA.first['id'], 'trk_2');

      // User B only has trk_2 liked.
      final resB = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library/liked'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(resB.statusCode, 200);
      final dataB =
          (jsonDecode(await resB.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dataB['totalCount'], 1);
      expect(dataB['totalDurationSeconds'], 185);
    });

    test('supports sorting (alphabetical, artist, duration) and filtering (ai_synthesized, genre, q)', () async {
      final artistSortRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library/liked?sort=artist'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(artistSortRes.statusCode, 200);
      final artistTracks =
          ((jsonDecode(await artistSortRes.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['tracks']
              as List<Object?>;
      // Kaelen Vance (trk_1) before Static Reverie (trk_2).
      expect((artistTracks.first as Map<String, Object?>)['id'], 'trk_1');

      final durationSortRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library/liked?sort=duration'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      final durationTracks =
          ((jsonDecode(await durationSortRes.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['tracks']
              as List<Object?>;
      expect((durationTracks.first as Map<String, Object?>)['id'], 'trk_1');

      final aiFilterRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/library/liked?filter=ai_synthesized',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      final aiData =
          (jsonDecode(await aiFilterRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(aiData['totalCount'], 2);
      expect(aiData['filteredCount'], 1);
      expect(
        ((aiData['tracks'] as List<Object?>).single
            as Map<String, Object?>)['id'],
        'trk_1',
      );

      final genreFilterRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/library/liked?genre=Tape%20Lo-Fi',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      final genreData =
          (jsonDecode(await genreFilterRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(genreData['filteredCount'], 1);
      expect(
        ((genreData['tracks'] as List<Object?>).single
            as Map<String, Object?>)['id'],
        'trk_2',
      );
    });

    test('adds and removes liked tracks idempotently, rejects missing tracks with 404, and syncs Main Library', () async {
      // Missing catalog track -> 404.
      final missingRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/library/liked/trk_missing'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(missingRes.statusCode, 404);

      // Add trk_3 -> 201 Created.
      final addRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/library/liked/trk_3'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(addRes.statusCode, 201);
      final addData =
          (jsonDecode(await addRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(addData['isLiked'], isTrue);
      expect(addData['added'], isTrue);

      // Duplicate add -> 200 OK (idempotent).
      final dupRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/library/liked/trk_3'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(dupRes.statusCode, 200);
      final dupData =
          (jsonDecode(await dupRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dupData['added'], isFalse);

      // Main Library count immediately reflects 3 liked tracks.
      final libRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      final libCounts =
          ((jsonDecode(await libRes.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['counts']
              as Map<String, Object?>;
      expect(libCounts['likedTracks'], 3);

      // Delete trk_2 for User A -> User B still keeps trk_2.
      final delRes = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/library/liked/trk_2'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(delRes.statusCode, 200);
      final delData =
          (jsonDecode(await delRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(delData['isLiked'], isFalse);
      expect(delData['removed'], isTrue);

      final resB = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library/liked'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      final dataB =
          (jsonDecode(await resB.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dataB['totalCount'], 1);
    });
  });

  group('/api/v1/library/albums endpoints', () {
    test('rejects unauthenticated GET, POST, and DELETE requests with 401 (SRS BR-001)', () async {
      final getRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library/albums'),
        ),
      );
      final postRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/library/albums/alb_1'),
        ),
      );
      final delRes = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/library/albums/alb_1'),
        ),
      );
      expect(getRes.statusCode, 401);
      expect(postRes.statusCode, 401);
      expect(delRes.statusCode, 401);
    });

    test('isolates saved albums per user and returns canonical coverUrl and aggregate counts', () async {
      final resA = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library/albums'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(resA.statusCode, 200);
      final dataA =
          (jsonDecode(await resA.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dataA['totalCount'], 1);
      expect(dataA['totalTracks'], 2);
      expect(dataA['availableGenres'], contains('Synthwave'));
      final albumA =
          (dataA['albums'] as List<Object?>).single as Map<String, Object?>;
      expect(albumA['id'], 'alb_1');
      expect(albumA['coverUrl'], '/api/v1/media/alb_1/cover');

      final resB = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library/albums'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(resB.statusCode, 200);
      final dataB =
          (jsonDecode(await resB.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dataB['totalCount'], 0);
      expect(dataB['albums'], isEmpty);
    });

    test('saves and removes albums idempotently, sorts/filters, rejects unknown albums with 404, and syncs Main Library', () async {
      // Unknown album -> 404.
      final missingRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/library/albums/alb_404'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(missingRes.statusCode, 404);

      // Save alb_2 -> 201 Created.
      final saveRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/library/albums/alb_2'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(saveRes.statusCode, 201);
      final saveData =
          (jsonDecode(await saveRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(saveData['isSaved'], isTrue);
      expect(saveData['added'], isTrue);

      // Duplicate save -> 200 OK (idempotent).
      final dupRes = await handler(
        Request(
          'POST',
          Uri.parse('http://localhost:8080/api/v1/library/albums/alb_2'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(dupRes.statusCode, 200);
      final dupData =
          (jsonDecode(await dupRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dupData['added'], isFalse);

      // Sort alphabetically -> Analog Drift (alb_2) before Midnight Horizon (alb_1).
      final alphaRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/library/albums?sort=alphabetical',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      final alphaAlbums =
          ((jsonDecode(await alphaRes.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['albums']
              as List<Object?>;
      expect((alphaAlbums.first as Map<String, Object?>)['id'], 'alb_2');

      // Sort by release_year -> 2026 (alb_1) before 2024 (alb_2).
      final yearRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/library/albums?sort=release_year',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      final yearAlbums =
          ((jsonDecode(await yearRes.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['albums']
              as List<Object?>;
      expect((yearAlbums.first as Map<String, Object?>)['id'], 'alb_1');

      // Filter by genre -> Tape Lo-Fi returns only alb_2.
      final genreRes = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/library/albums?genre=Tape%20Lo-Fi',
          ),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      final genreData =
          (jsonDecode(await genreRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(genreData['totalCount'], 2);
      expect(genreData['filteredCount'], 1);
      expect(
        ((genreData['albums'] as List<Object?>).single
            as Map<String, Object?>)['id'],
        'alb_2',
      );

      // Main Library overview counts immediately reflect 2 saved albums.
      final libRes = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/library'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      final libCounts =
          ((jsonDecode(await libRes.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['counts']
              as Map<String, Object?>;
      expect(libCounts['savedAlbums'], 2);

      // Remove alb_1 -> 200 OK.
      final delRes = await handler(
        Request(
          'DELETE',
          Uri.parse('http://localhost:8080/api/v1/library/albums/alb_1'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(delRes.statusCode, 200);
      final delData =
          (jsonDecode(await delRes.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(delData['isSaved'], isFalse);
      expect(delData['removed'], isTrue);
    });
  });

  group('/api/v1/library/albums endpoints', () {
    test(
      'rejects unauthenticated GET, POST, and DELETE requests with 401 (SRS BR-001)',
      () async {
        final getRes = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/library/albums'),
          ),
        );
        final postRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/library/albums/alb_1'),
          ),
        );
        final delRes = await handler(
          Request(
            'DELETE',
            Uri.parse('http://localhost:8080/api/v1/library/albums/alb_1'),
          ),
        );
        expect(getRes.statusCode, 401);
        expect(postRes.statusCode, 401);
        expect(delRes.statusCode, 401);
      },
    );

    test(
      'isolates saved albums per user and returns canonical coverUrl and aggregate counts',
      () async {
        final resA = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/library/albums'),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        expect(resA.statusCode, 200);
        final dataA =
            (jsonDecode(await resA.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        expect(dataA['totalCount'], 1);
        expect(dataA['totalTracks'], 2);
        expect(dataA['availableGenres'], contains('Synthwave'));
        final albumA =
            (dataA['albums'] as List<Object?>).single as Map<String, Object?>;
        expect(albumA['id'], 'alb_1');
        expect(albumA['coverUrl'], '/api/v1/media/alb_1/cover');

        final resB = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/library/albums'),
            headers: <String, String>{'authorization': 'Bearer $userBToken'},
          ),
        );
        expect(resB.statusCode, 200);
        final dataB =
            (jsonDecode(await resB.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        expect(dataB['totalCount'], 0);
        expect(dataB['albums'], isEmpty);
      },
    );

    test(
      'saves and removes albums idempotently, sorts/filters, rejects unknown albums with 404, and syncs Main Library',
      () async {
        // Unknown album -> 404.
        final missingRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/library/albums/alb_404'),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        expect(missingRes.statusCode, 404);

        // Save alb_2 -> 201 Created.
        final saveRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/library/albums/alb_2'),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        expect(saveRes.statusCode, 201);
        final saveData =
            (jsonDecode(await saveRes.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        expect(saveData['isSaved'], isTrue);
        expect(saveData['added'], isTrue);

        // Duplicate save -> 200 OK (idempotent).
        final dupRes = await handler(
          Request(
            'POST',
            Uri.parse('http://localhost:8080/api/v1/library/albums/alb_2'),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        expect(dupRes.statusCode, 200);
        final dupData =
            (jsonDecode(await dupRes.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        expect(dupData['added'], isFalse);

        // Sort alphabetically -> Analog Drift (alb_2) before Midnight Horizon (alb_1).
        final alphaRes = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/library/albums?sort=alphabetical',
            ),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        final alphaAlbums =
            ((jsonDecode(await alphaRes.readAsString())
                        as Map<String, Object?>)['data']
                    as Map<String, Object?>)['albums']
                as List<Object?>;
        expect((alphaAlbums.first as Map<String, Object?>)['id'], 'alb_2');

        // Sort by release_year -> 2026 (alb_1) before 2024 (alb_2).
        final yearRes = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/library/albums?sort=release_year',
            ),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        final yearAlbums =
            ((jsonDecode(await yearRes.readAsString())
                        as Map<String, Object?>)['data']
                    as Map<String, Object?>)['albums']
                as List<Object?>;
        expect((yearAlbums.first as Map<String, Object?>)['id'], 'alb_1');

        // Filter by genre -> Tape Lo-Fi returns only alb_2.
        final genreRes = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/library/albums?genre=Tape%20Lo-Fi',
            ),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        final genreData =
            (jsonDecode(await genreRes.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        expect(genreData['totalCount'], 2);
        expect(genreData['filteredCount'], 1);
        expect(
          ((genreData['albums'] as List<Object?>).single
              as Map<String, Object?>)['id'],
          'alb_2',
        );

        // Main Library overview counts immediately reflect 2 saved albums.
        final libRes = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/library'),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        final libCounts =
            ((jsonDecode(await libRes.readAsString())
                        as Map<String, Object?>)['data']
                    as Map<String, Object?>)['counts']
                as Map<String, Object?>;
        expect(libCounts['savedAlbums'], 2);

        // Remove alb_1 -> 200 OK.
        final delRes = await handler(
          Request(
            'DELETE',
            Uri.parse('http://localhost:8080/api/v1/library/albums/alb_1'),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        expect(delRes.statusCode, 200);
        final delData =
            (jsonDecode(await delRes.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        expect(delData['isSaved'], isFalse);
        expect(delData['removed'], isTrue);
      },
    );
  });
}
