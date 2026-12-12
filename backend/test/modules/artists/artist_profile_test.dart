import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryArtistProfileStore
    implements ArtistProfileRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, ArtistRecord> artists = <String, ArtistRecord>{};
  final List<CatalogTrackRecord> tracks = <CatalogTrackRecord>[];
  final List<AlbumRecord> albums = <AlbumRecord>[];
  final List<
    ({
      ArtistAppearsOnPlaylist playlist,
      String visibility,
      String ownerId,
      List<String> trackIds,
    })
  >
  playlists = [];
  final Map<String, Set<String>> followedByUser = <String, Set<String>>{};
  final Map<String, Set<String>> likedTracksByUser = <String, Set<String>>{};
  final Map<String, Set<String>> savedAlbumsByUser = <String, Set<String>>{};

  @override
  Future<ArtistRecord?> findArtistById(String artistId) async =>
      artists[artistId];

  @override
  Future<List<CatalogTrackRecord>> findPopularTracksByArtist(
    String artistId, {
    int limit = 10,
  }) async {
    final matching = tracks.where((t) => t.artistId == artistId).toList()
      ..sort((a, b) => b.playCount.compareTo(a.playCount));
    return matching.take(limit).toList(growable: false);
  }

  @override
  Future<List<AlbumRecord>> findAlbumsByArtist(String artistId) async {
    final matching = albums.where((a) => a.artistId == artistId).toList()
      ..sort((a, b) => (b.releaseYear ?? 0).compareTo(a.releaseYear ?? 0));
    return matching;
  }

  @override
  Future<List<ArtistAppearsOnPlaylist>> findAppearsOnPlaylists({
    required List<String> trackIds,
    String? userId,
    int limit = 6,
  }) async {
    final idSet = trackIds.toSet();
    final visible = <ArtistAppearsOnPlaylist>[];
    for (final entry in playlists) {
      final hasTrack = entry.trackIds.any(idSet.contains);
      final canView =
          entry.visibility == 'public' ||
          (userId != null && userId.isNotEmpty && entry.ownerId == userId);
      if (hasTrack && canView) {
        visible.add(entry.playlist);
        if (visible.length >= limit) break;
      }
    }
    return visible;
  }

  @override
  Future<List<ArtistRecord>> findRelatedArtists({
    required String artistId,
    required List<String> genres,
    int limit = 8,
  }) async {
    final genreSet = genres.toSet();
    return artists.values
        .where(
          (a) =>
              a.artistId != artistId &&
              (genreSet.isEmpty || a.genres.any(genreSet.contains)),
        )
        .take(limit)
        .toList(growable: false);
  }

  @override
  Future<bool> isFollowingArtist({
    required String userId,
    required String artistId,
  }) async {
    return followedByUser[userId]?.contains(artistId) ?? false;
  }

  @override
  Future<Set<String>> findLikedTrackIds({
    required String userId,
    required List<String> trackIds,
  }) async {
    final liked = likedTracksByUser[userId] ?? const <String>{};
    return trackIds.where(liked.contains).toSet();
  }

  @override
  Future<Set<String>> findSavedAlbumIds({
    required String userId,
    required List<String> albumIds,
  }) async {
    final saved = savedAlbumsByUser[userId] ?? const <String>{};
    return albumIds.where(saved.contains).toSet();
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-artist-profile-module';
  late _InMemoryArtistProfileStore store;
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

    store = _InMemoryArtistProfileStore();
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

    store.artists['art_1'] = const ArtistRecord(
      artistId: 'art_1',
      name: 'Kaelen Vance',
      bio: 'Modular synthesizer composer crafting nocturnal soundscapes.',
      imageUrl: '/api/v1/media/art_1/avatar',
      monthlyListeners: 348920,
      verified: true,
      genres: <String>['Synthwave', 'Dark Ambient'],
    );
    store.artists['art_2'] = const ArtistRecord(
      artistId: 'art_2',
      name: 'Sable Synth',
      monthlyListeners: 214000,
      genres: <String>['Synthwave'],
    );
    store.artists['art_3'] = const ArtistRecord(
      artistId: 'art_3',
      name: 'Acoustic Folk Trio',
      monthlyListeners: 12000,
      genres: <String>['Acoustic'],
    );

    store.tracks.addAll(const <CatalogTrackRecord>[
      CatalogTrackRecord(
        trackId: 'trk_1',
        title: 'Neon Rain Arpeggio',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        albumId: 'alb_1',
        audioUrl: '/api/v1/media/trk_1/stream',
        durationSeconds: 222,
        genres: <String>['Synthwave'],
        bpm: 118,
        playCount: 980450,
      ),
      CatalogTrackRecord(
        trackId: 'trk_2',
        title: 'Midnight Resonance',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        albumId: 'alb_1',
        audioUrl: '/api/v1/media/trk_2/stream',
        durationSeconds: 258,
        genres: <String>['Synthwave'],
        bpm: 124,
        isAiSynthesized: true,
        playCount: 1420890,
      ),
    ]);

    store.albums.addAll(const <AlbumRecord>[
      AlbumRecord(
        albumId: 'alb_1',
        title: 'Cybernetic Drift',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        releaseYear: 2026,
        trackIds: <String>['trk_2', 'trk_1'],
      ),
      AlbumRecord(
        albumId: 'alb_2',
        title: 'Midnight Overdrive',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        releaseYear: 2024,
        trackIds: <String>['trk_1'],
      ),
    ]);

    store.playlists.addAll([
      (
        playlist: const ArtistAppearsOnPlaylist(
          playlistId: 'pl_pub',
          name: 'Night Drive Editorial',
          description: 'Public synth selection',
          trackCount: 12,
        ),
        visibility: 'public',
        ownerId: 'editorial',
        trackIds: const <String>['trk_2'],
      ),
      (
        playlist: const ArtistAppearsOnPlaylist(
          playlistId: 'pl_b_private',
          name: 'Bob Private Mix',
          trackCount: 3,
        ),
        visibility: 'private',
        ownerId: 'usr_b',
        trackIds: const <String>['trk_2'],
      ),
    ]);

    store.followedByUser['usr_a'] = <String>{'art_1'};
    store.likedTracksByUser['usr_a'] = <String>{'trk_2'};
    store.savedAlbumsByUser['usr_a'] = <String>{'alb_1'};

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
    final artistRoutes = ArtistProfileRoutes(
      controller: ArtistProfileController(
        service: ArtistProfileService(store),
        sessionService: sessionService,
      ),
    );

    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        artistsRouter: artistRoutes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  group('GET /api/v1/artists/<artistId>', () {
    test('returns guest-safe artist profile, ranked tracks, albums, public appearsOn playlists, and genre-related artists', () async {
      final res = await handler(
        Request('GET', Uri.parse('http://localhost:8080/api/v1/artists/art_1')),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;

      final artist = data['artist'] as Map<String, Object?>;
      expect(artist['id'], 'art_1');
      expect(artist['name'], 'Kaelen Vance');
      expect(artist['verified'], isTrue);
      expect(data['isFollowing'], isFalse);

      final popular = (data['popularTracks'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(popular, hasLength(2));
      // Ranked by playCount descending: trk_2 (1.42M) before trk_1 (980k).
      expect(popular[0]['id'], 'trk_2');
      expect(popular[0]['rank'], 1);
      expect(popular[0]['isLiked'], isFalse);

      final albums = (data['albums'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(albums, hasLength(2));
      expect(albums.first['id'], 'alb_1');

      // Public playlist shown; Bob's private playlist MUST NOT leak!
      final appearsOn = (data['appearsOn'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(appearsOn, hasLength(1));
      expect(appearsOn.single['id'], 'pl_pub');

      // Related artists matched by genre overlap (Sable Synth, not Acoustic Trio).
      final related = (data['relatedArtists'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(related, hasLength(1));
      expect(related.single['id'], 'art_2');
    });

    test('projects user-scoped isFollowing, isLiked, and owned private appearsOn playlists without leaking other users', () async {
      final resA = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/artists/art_1'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(resA.statusCode, 200);
      final dataA =
          (jsonDecode(await resA.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dataA['isFollowing'], isTrue);
      final tracksA = (dataA['popularTracks'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(tracksA[0]['isLiked'], isTrue);
      final appearsA = (dataA['appearsOn'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(appearsA.any((p) => p['id'] == 'pl_b_private'), isFalse);

      // User B sees their own private playlist + isFollowing: false.
      final resB = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/artists/art_1'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(resB.statusCode, 200);
      final dataB =
          (jsonDecode(await resB.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dataB['isFollowing'], isFalse);
      final appearsB = (dataB['appearsOn'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(appearsB, hasLength(2));
    });

    test(
      'returns 401 for invalid Bearer token and 404 for unknown artist ID',
      () async {
        final invalidAuth = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/artists/art_1'),
            headers: const <String, String>{
              'authorization': 'Bearer bad.jwt.token',
            },
          ),
        );
        expect(invalidAuth.statusCode, 401);

        final missingArtist = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/artists/art_missing'),
          ),
        );
        expect(missingArtist.statusCode, 404);
      },
    );
  });

  group('GET /api/v1/artists/<artistId>/discography', () {
    setUp(() {
      store.albums.addAll(const <AlbumRecord>[
        AlbumRecord(
          albumId: 'alb_3',
          title: 'Synthetic Echoes',
          artistId: 'art_1',
          artistName: 'Kaelen Vance',
          releaseYear: 2025,
          releaseType: 'single',
          genres: <String>['Synthwave'],
          trackIds: <String>['trk_1'],
        ),
        AlbumRecord(
          albumId: 'alb_4',
          title: 'Nocturnal Anthology',
          artistId: 'art_1',
          artistName: 'Kaelen Vance',
          releaseYear: 2023,
          releaseType: 'compilation',
          genres: <String>['Dark Ambient'],
          trackIds: <String>[
            'trk_1',
            'trk_2',
            'trk_3',
            'trk_4',
            'trk_5',
            'trk_6',
            'trk_7',
            'trk_8',
          ],
        ),
      ]);
      store.albums[0] = const AlbumRecord(
        albumId: 'alb_1',
        title: 'Cybernetic Drift',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        releaseYear: 2026,
        releaseType: 'album',
        genres: <String>['Synthwave'],
        trackIds: <String>['trk_2', 'trk_1'],
      );
    });

    test('returns categorized discography counts, chronological eras, filtering, sorting, and pagination', () async {
      final res = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/artists/art_1/discography?page=1&limit=2',
          ),
        ),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;

      final counts = data['counts'] as Map<String, Object?>;
      expect(counts['all'], 4);
      expect(counts['albums'], 1);
      expect(counts['singlesEps'], 2);
      expect(counts['compilations'], 1);

      final pagination = data['pagination'] as Map<String, Object?>;
      expect(pagination['page'], 1);
      expect(pagination['totalItems'], 4);
      expect(pagination['totalPages'], 2);
      expect(pagination['hasMore'], isTrue);

      final page1 = (data['releases'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(page1, hasLength(2));
      expect(page1.first['id'], 'alb_1');
      expect(page1.first['isSaved'], isFalse);

      // Page 2 returns remaining 2 releases with hasMore: false.
      final res2 = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/artists/art_1/discography?page=2&limit=2',
          ),
        ),
      );
      final data2 =
          (jsonDecode(await res2.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect((data2['pagination'] as Map<String, Object?>)['hasMore'], isFalse);
      expect((data2['releases'] as List<Object?>), hasLength(2));

      // Filter by albums only.
      final albumsOnly = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/artists/art_1/discography?type=albums',
          ),
        ),
      );
      final albumsList =
          ((jsonDecode(await albumsOnly.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['releases']
              as List<Object?>;
      expect(albumsList, hasLength(1));
      expect((albumsList.single as Map<String, Object?>)['id'], 'alb_1');

      // Sort by most_tracks -> alb_4 (8 tracks) comes first.
      final mostTracks = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/artists/art_1/discography?sort=most_tracks',
          ),
        ),
      );
      final mostList =
          ((jsonDecode(await mostTracks.readAsString())
                      as Map<String, Object?>)['data']
                  as Map<String, Object?>)['releases']
              as List<Object?>;
      expect((mostList.first as Map<String, Object?>)['id'], 'alb_4');
    });

    test('projects per-user isSaved state, rejects invalid JWT with 401, and returns 404 for unknown artist', () async {
      final resA = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/artists/art_1/discography'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(resA.statusCode, 200);
      final releasesA =
          (((jsonDecode(await resA.readAsString())
                          as Map<String, Object?>)['data']
                      as Map<String, Object?>)['releases']
                  as List<Object?>)
              .cast<Map<String, Object?>>();
      expect(
        releasesA.firstWhere((r) => r['id'] == 'alb_1')['isSaved'],
        isTrue,
      );

      final resB = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/artists/art_1/discography'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      final releasesB =
          (((jsonDecode(await resB.readAsString())
                          as Map<String, Object?>)['data']
                      as Map<String, Object?>)['releases']
                  as List<Object?>)
              .cast<Map<String, Object?>>();
      expect(
        releasesB.firstWhere((r) => r['id'] == 'alb_1')['isSaved'],
        isFalse,
      );

      final invalidJwt = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/artists/art_1/discography'),
          headers: const <String, String>{
            'authorization': 'Bearer malformed.jwt',
          },
        ),
      );
      expect(invalidJwt.statusCode, 401);

      final missingArtist = await handler(
        Request(
          'GET',
          Uri.parse(
            'http://localhost:8080/api/v1/artists/art_unknown/discography',
          ),
        ),
      );
      expect(missingArtist.statusCode, 404);
    });
  });

  group('GET /api/v1/artists/<artistId>/discography', () {
    setUp(() {
      store.albums.addAll(const <AlbumRecord>[
        AlbumRecord(
          albumId: 'alb_3',
          title: 'Synthetic Echoes',
          artistId: 'art_1',
          artistName: 'Kaelen Vance',
          releaseYear: 2025,
          releaseType: 'single',
          genres: <String>['Synthwave'],
          trackIds: <String>['trk_1'],
        ),
        AlbumRecord(
          albumId: 'alb_4',
          title: 'Nocturnal Anthology',
          artistId: 'art_1',
          artistName: 'Kaelen Vance',
          releaseYear: 2023,
          releaseType: 'compilation',
          genres: <String>['Dark Ambient'],
          trackIds: <String>[
            'trk_1',
            'trk_2',
            'trk_3',
            'trk_4',
            'trk_5',
            'trk_6',
            'trk_7',
            'trk_8',
          ],
        ),
      ]);
      store.albums[0] = const AlbumRecord(
        albumId: 'alb_1',
        title: 'Cybernetic Drift',
        artistId: 'art_1',
        artistName: 'Kaelen Vance',
        releaseYear: 2026,
        releaseType: 'album',
        genres: <String>['Synthwave'],
        trackIds: <String>['trk_2', 'trk_1'],
      );
    });

    test(
      'returns categorized discography counts, chronological eras, filtering, sorting, and pagination',
      () async {
        final res = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/artists/art_1/discography?page=1&limit=2',
            ),
          ),
        );
        expect(res.statusCode, 200);
        final data =
            (jsonDecode(await res.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;

        final counts = data['counts'] as Map<String, Object?>;
        expect(counts['all'], 4);
        expect(counts['albums'], 1);
        expect(counts['singlesEps'], 2);
        expect(counts['compilations'], 1);

        final pagination = data['pagination'] as Map<String, Object?>;
        expect(pagination['page'], 1);
        expect(pagination['totalItems'], 4);
        expect(pagination['totalPages'], 2);
        expect(pagination['hasMore'], isTrue);

        final page1 = (data['releases'] as List<Object?>)
            .cast<Map<String, Object?>>();
        expect(page1, hasLength(2));
        expect(page1.first['id'], 'alb_1');
        expect(page1.first['isSaved'], isFalse);

        // Page 2 returns remaining 2 releases with hasMore: false.
        final res2 = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/artists/art_1/discography?page=2&limit=2',
            ),
          ),
        );
        final data2 =
            (jsonDecode(await res2.readAsString())
                    as Map<String, Object?>)['data']
                as Map<String, Object?>;
        expect((data2['pagination'] as Map<String, Object?>)['hasMore'], isFalse);
        expect((data2['releases'] as List<Object?>), hasLength(2));

        // Filter by albums only.
        final albumsOnly = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/artists/art_1/discography?type=albums',
            ),
          ),
        );
        final albumsList =
            ((jsonDecode(await albumsOnly.readAsString())
                        as Map<String, Object?>)['data']
                    as Map<String, Object?>)['releases']
                as List<Object?>;
        expect(albumsList, hasLength(1));
        expect((albumsList.single as Map<String, Object?>)['id'], 'alb_1');

        // Sort by most_tracks -> alb_4 (8 tracks) comes first.
        final mostTracks = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/artists/art_1/discography?sort=most_tracks',
            ),
          ),
        );
        final mostList =
            ((jsonDecode(await mostTracks.readAsString())
                        as Map<String, Object?>)['data']
                    as Map<String, Object?>)['releases']
                as List<Object?>;
        expect((mostList.first as Map<String, Object?>)['id'], 'alb_4');
      },
    );

    test(
      'projects per-user isSaved state, rejects invalid JWT with 401, and returns 404 for unknown artist',
      () async {
        final resA = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/artists/art_1/discography'),
            headers: <String, String>{'authorization': 'Bearer $userAToken'},
          ),
        );
        expect(resA.statusCode, 200);
        final releasesA =
            (((jsonDecode(await resA.readAsString())
                        as Map<String, Object?>)['data']
                    as Map<String, Object?>)['releases']
                as List<Object?>).cast<Map<String, Object?>>();
        expect(
          releasesA.firstWhere((r) => r['id'] == 'alb_1')['isSaved'],
          isTrue,
        );

        final resB = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/artists/art_1/discography'),
            headers: <String, String>{'authorization': 'Bearer $userBToken'},
          ),
        );
        final releasesB =
            (((jsonDecode(await resB.readAsString())
                        as Map<String, Object?>)['data']
                    as Map<String, Object?>)['releases']
                as List<Object?>).cast<Map<String, Object?>>();
        expect(
          releasesB.firstWhere((r) => r['id'] == 'alb_1')['isSaved'],
          isFalse,
        );

        final invalidJwt = await handler(
          Request(
            'GET',
            Uri.parse('http://localhost:8080/api/v1/artists/art_1/discography'),
            headers: const <String, String>{
              'authorization': 'Bearer malformed.jwt',
            },
          ),
        );
        expect(invalidJwt.statusCode, 401);

        final missingArtist = await handler(
          Request(
            'GET',
            Uri.parse(
              'http://localhost:8080/api/v1/artists/art_unknown/discography',
            ),
          ),
        );
        expect(missingArtist.statusCode, 404);
      },
    );
  });
}
