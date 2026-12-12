import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryAlbumDetailsStore
    implements AlbumDetailsRepository, SessionRepository {
  final Map<String, AuthUserRecord> users = <String, AuthUserRecord>{};
  final Map<String, AuthSessionRecord> sessions = <String, AuthSessionRecord>{};
  final Map<String, AlbumRecord> albums = <String, AlbumRecord>{};
  final Map<String, AlbumArtistSummary> artists =
      <String, AlbumArtistSummary>{};
  final Map<String, CatalogTrackRecord> tracks = <String, CatalogTrackRecord>{};
  final Map<String, Set<String>> savedAlbumsByUser = <String, Set<String>>{};
  final Map<String, Set<String>> likedTracksByUser = <String, Set<String>>{};

  @override
  Future<AlbumRecord?> findAlbumById(String albumId) async => albums[albumId];

  @override
  Future<AlbumArtistSummary?> findArtistById(String artistId) async =>
      artists[artistId];

  @override
  Future<List<CatalogTrackRecord>> findTracksForAlbum({
    required String albumId,
    required List<String> trackIds,
  }) async {
    final seen = <String>{};
    final result = <CatalogTrackRecord>[];
    for (final id in trackIds) {
      final track = tracks[id];
      if (track != null && seen.add(id)) {
        result.add(track);
      }
    }
    for (final track in tracks.values) {
      if (track.albumId == albumId && seen.add(track.trackId)) {
        result.add(track);
      }
    }
    return result;
  }

  @override
  Future<bool> isAlbumSavedByUser({
    required String userId,
    required String albumId,
  }) async {
    return savedAlbumsByUser[userId]?.contains(albumId) ?? false;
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
  Future<AuthSessionRecord?> findSessionById(String sessionId) async =>
      sessions[sessionId];

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => users[userId];
}

void main() {
  const testSecret = 'test-signing-secret-for-album-details-module';
  late _InMemoryAlbumDetailsStore store;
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

    store = _InMemoryAlbumDetailsStore();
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

    store.artists['art_1'] = const AlbumArtistSummary(
      artistId: 'art_1',
      name: 'Kaelen Vance',
      bio: 'Modular synth composer working across analog and ambient textures.',
      imageUrl: '/api/v1/media/art_1/avatar',
      genres: <String>['Synthwave', 'Ambient'],
    );
    store.albums['alb_1'] = const AlbumRecord(
      albumId: 'alb_1',
      title: 'Cybernetic Drift',
      artistId: 'art_1',
      artistName: 'Kaelen Vance',
      coverUrl: '/api/v1/media/alb_1/cover',
      releaseYear: 2026,
      description: 'Nocturnal synth suite recorded on hardware arpeggiators.',
      producer: 'Kaelen Vance',
      genres: <String>['Synthwave'],
      trackIds: <String>['trk_2', 'trk_1'],
    );
    store.tracks['trk_1'] = const CatalogTrackRecord(
      trackId: 'trk_1',
      title: 'Neon Rain Arpeggio',
      artistId: 'art_1',
      artistName: 'Kaelen Vance',
      albumId: 'alb_1',
      audioUrl: '/api/v1/media/trk_1/stream',
      durationSeconds: 222,
      genres: <String>['Synthwave'],
      bpm: 118,
      isAiSynthesized: false,
    );
    store.tracks['trk_2'] = const CatalogTrackRecord(
      trackId: 'trk_2',
      title: 'Midnight Resonance',
      artistId: 'art_1',
      artistName: 'Kaelen Vance',
      albumId: 'alb_1',
      audioUrl: '/api/v1/media/trk_2/stream',
      durationSeconds: 258,
      genres: <String>['Ambient'],
      bpm: 124,
      isAiSynthesized: true,
    );
    // Extra track linked only via `tracks.albumId == 'alb_1'`.
    store.tracks['trk_3'] = const CatalogTrackRecord(
      trackId: 'trk_3',
      title: 'Solaris Interlude',
      artistId: 'art_1',
      artistName: 'Kaelen Vance',
      albumId: 'alb_1',
      audioUrl: '/api/v1/media/trk_3/stream',
      durationSeconds: 105,
      genres: <String>['Ambient'],
      isAiSynthesized: false,
    );

    store.savedAlbumsByUser['usr_a'] = <String>{'alb_1'};
    store.likedTracksByUser['usr_a'] = <String>{'trk_2'};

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
    final albumRoutes = AlbumDetailsRoutes(
      controller: AlbumDetailsController(
        service: AlbumDetailsService(store),
        sessionService: sessionService,
      ),
    );

    handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(HealthController(config: config)),
        albumsRouter: albumRoutes.router,
      ),
      logSink: (_) {},
    ).buildHandler();
  });

  group('GET /api/v1/albums/<albumId>', () {
    test('returns guest-safe album details with artist info, ordered tracklist, and real duration sum', () async {
      final res = await handler(
        Request('GET', Uri.parse('http://localhost:8080/api/v1/albums/alb_1')),
      );
      expect(res.statusCode, 200);
      final data =
          (jsonDecode(await res.readAsString()) as Map<String, Object?>)['data']
              as Map<String, Object?>;

      final album = data['album'] as Map<String, Object?>;
      expect(album['id'], 'alb_1');
      expect(album['title'], 'Cybernetic Drift');
      expect(album['coverUrl'], '/api/v1/media/alb_1/cover');
      expect(album['genres'], containsAll(<String>['Synthwave', 'Ambient']));

      final artist = data['artist'] as Map<String, Object?>;
      expect(artist['id'], 'art_1');
      expect(artist['name'], 'Kaelen Vance');

      expect(data['trackCount'], 3);
      expect(data['totalDurationSeconds'], 258 + 222 + 105);
      expect(data['aiSynthesizedCount'], 1);
      expect(data['isSaved'], isFalse);

      final tracks = (data['tracks'] as List<Object?>)
          .cast<Map<String, Object?>>();
      // Respects album.trackIds order first (trk_2, trk_1), then fallback albumId track (trk_3).
      expect(tracks[0]['id'], 'trk_2');
      expect(tracks[0]['trackNumber'], 1);
      expect(tracks[0]['isLiked'], isFalse);
      expect(tracks[1]['id'], 'trk_1');
      expect(tracks[1]['trackNumber'], 2);
      expect(tracks[2]['id'], 'trk_3');
      expect(tracks[2]['trackNumber'], 3);
    });

    test('projects strictly user-scoped isSaved and per-track isLiked for authenticated sessions (SRS BR-002)', () async {
      final resA = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/albums/alb_1'),
          headers: <String, String>{'authorization': 'Bearer $userAToken'},
        ),
      );
      expect(resA.statusCode, 200);
      final dataA =
          (jsonDecode(await resA.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dataA['isSaved'], isTrue);
      final tracksA = (dataA['tracks'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(tracksA[0]['isLiked'], isTrue);
      expect(tracksA[1]['isLiked'], isFalse);

      // User B has not saved alb_1 or liked trk_2.
      final resB = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/albums/alb_1'),
          headers: <String, String>{'authorization': 'Bearer $userBToken'},
        ),
      );
      expect(resB.statusCode, 200);
      final dataB =
          (jsonDecode(await resB.readAsString())
                  as Map<String, Object?>)['data']
              as Map<String, Object?>;
      expect(dataB['isSaved'], isFalse);
      final tracksB = (dataB['tracks'] as List<Object?>)
          .cast<Map<String, Object?>>();
      expect(tracksB[0]['isLiked'], isFalse);
    });

    test('returns 401 for malformed or invalid Bearer tokens and 404 for unknown album IDs', () async {
      final invalidAuth = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/albums/alb_1'),
          headers: const <String, String>{
            'authorization': 'Bearer invalid.jwt.token',
          },
        ),
      );
      expect(invalidAuth.statusCode, 401);

      final missingAlbum = await handler(
        Request(
          'GET',
          Uri.parse('http://localhost:8080/api/v1/albums/alb_missing'),
        ),
      );
      expect(missingAlbum.statusCode, 404);
    });
  });
}
