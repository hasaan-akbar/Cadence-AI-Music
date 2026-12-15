import 'dart:convert';

import 'package:cadence_ai_backend/backend.dart';
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

class _InMemoryPrefsRepo implements UserPreferencesRepository {
  _InMemoryPrefsRepo(this.prefsByUser);

  final Map<String, UserPreferencesModel> prefsByUser;

  @override
  Future<UserPreferencesModel?> findPreferencesByUserId(String userId) async =>
      prefsByUser[userId];

  @override
  Future<UserPreferencesModel?> updatePreferences({
    required String userId,
    required UpdatePreferencesDto update,
  }) async => prefsByUser[userId];
}

class _InMemoryHomeRepo implements HomeDiscoveryRepository {
  final List<String> recordedPlays = <String>[];

  static const _track = CatalogTrackRecord(
    trackId: 'trk_synth_1',
    title: 'Neon Drift',
    artistId: 'art_1',
    artistName: 'Synth Pilot',
    audioUrl: 'https://example.com/neon.mp3',
    durationSeconds: 180,
    genres: <String>['Synthwave'],
    categories: <String>['Late Night'],
    trendingScore: 400,
  );

  @override
  Future<List<CatalogTrackRecord>> fetchCatalogTracks({
    String? category,
    int limit = 40,
  }) async => const <CatalogTrackRecord>[_track];

  @override
  Future<CatalogTrackRecord?> findTrackById(String trackId) async =>
      trackId == _track.trackId ? _track : null;

  @override
  Future<List<String>> fetchUserFavoriteGenres(String userId) async =>
      const <String>['Synthwave'];

  @override
  Future<List<CatalogTrackRecord>> fetchRecentlyPlayedTracks(
    String userId, {
    int limit = 10,
  }) async => const <CatalogTrackRecord>[];

  @override
  Future<Set<String>> fetchLikedTrackIds(String userId) async =>
      const <String>{};

  @override
  Future<void> recordListeningHistory({
    required String userId,
    required String trackId,
    required int listenedSeconds,
    required String source,
  }) async {
    recordedPlays.add('$userId:$trackId');
  }

  @override
  Future<bool> toggleTrackLike({
    required String userId,
    required String trackId,
  }) async => true;
}

class _PrivacySecurityRepo implements UserSecurityRepository {
  final Map<String, int> listeningCounts = <String, int>{
    'usr_alice': 5,
    'usr_bob': 3,
  };
  final Map<String, int> searchCounts = <String, int>{
    'usr_alice': 4,
    'usr_bob': 2,
  };

  @override
  Future<int> clearListeningHistory(String userId) async {
    final removed = listeningCounts[userId] ?? 0;
    listeningCounts[userId] = 0;
    return removed;
  }

  @override
  Future<int> clearSearchHistory(String userId) async {
    final removed = searchCounts[userId] ?? 0;
    searchCounts[userId] = 0;
    return removed;
  }

  @override
  Future<AccountDataExportModel?> buildAccountDataExport(String userId) async =>
      null;

  @override
  Future<void> deleteAccountAndUserData(String userId) async {}

  @override
  Future<SecurityAccountRecord?> findSecurityAccount(String userId) async =>
      null;

  @override
  Future<List<ActiveSessionView>> listActiveSessions({
    required String userId,
    required String? currentSessionId,
  }) async => const <ActiveSessionView>[];

  @override
  Future<int> revokeOtherSessions({
    required String userId,
    required String? keepSessionId,
  }) async => 0;

  @override
  Future<bool> revokeOwnedSession({
    required String userId,
    required String sessionId,
  }) async => false;

  @override
  Future<void> updatePasswordAndRevokeOthers({
    required String userId,
    required String newPasswordHash,
    required String? keepSessionId,
  }) async {}
}

class _StubSessionRepo implements SessionRepository {
  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async => null;

  @override
  Future<AuthUserRecord?> findUserById(String userId) async => null;
}

void main() {
  test('privateSession and saveListeningHistory actively suppress recording plays, and personalizationEnabled suppresses genre boosting', () async {
    final homeRepo = _InMemoryHomeRepo();
    final prefsRepo = _InMemoryPrefsRepo(<String, UserPreferencesModel>{
      'usr_normal': const UserPreferencesModel(
        userId: 'usr_normal',
        favoriteGenres: <String>['Synthwave'],
        privateSession: false,
        saveListeningHistory: true,
        personalizationEnabled: true,
      ),
      'usr_private': const UserPreferencesModel(
        userId: 'usr_private',
        favoriteGenres: <String>['Synthwave'],
        privateSession: true,
        saveListeningHistory: true,
        personalizationEnabled: false,
      ),
      'usr_paused': const UserPreferencesModel(
        userId: 'usr_paused',
        favoriteGenres: <String>['Synthwave'],
        privateSession: false,
        saveListeningHistory: false,
        personalizationEnabled: true,
      ),
    });

    final service = HomeDiscoveryService(
      homeRepo,
      preferencesRepository: prefsRepo,
    );

    final dto = const RecordPlayDto(
      trackId: 'trk_synth_1',
      listenedSeconds: 120,
      source: 'home',
    );

    // Normal user records play
    expect(await service.recordPlay(userId: 'usr_normal', dto: dto), isTrue);
    expect(homeRepo.recordedPlays, contains('usr_normal:trk_synth_1'));

    // Private session suppresses play recording
    expect(await service.recordPlay(userId: 'usr_private', dto: dto), isFalse);
    expect(homeRepo.recordedPlays, isNot(contains('usr_private:trk_synth_1')));

    // saveListeningHistory=false suppresses play recording
    expect(await service.recordPlay(userId: 'usr_paused', dto: dto), isFalse);
    expect(homeRepo.recordedPlays, isNot(contains('usr_paused:trk_synth_1')));

    // personalizationEnabled=true produces genre-personalized reason
    final personalizedRecs = await service.getDiscoveryRecommendations(
      userId: 'usr_normal',
    );
    final normalItems = personalizedRecs['recommendations'] as List;
    expect((normalItems.first as Map)['reason'], 'Because you like Synthwave');

    // personalizationEnabled=false suppresses personal genre boosting
    final nonPersonalizedRecs = await service.getDiscoveryRecommendations(
      userId: 'usr_private',
    );
    expect(nonPersonalizedRecs['favoriteGenres'], isEmpty);
    final privateItems = nonPersonalizedRecs['recommendations'] as List;
    expect(
      (privateItems.first as Map)['reason'],
      isNot(contains('Because you like')),
    );
  });

  test('DELETE /api/v1/users/me/privacy/listening-history and search-history enforce auth & owner isolation', () async {
    const secret = 'test-secret-privacy-clear';
    final env = EnvironmentConfig.fromMap(const <String, String>{
      'APP_ENV': 'test',
      'JWT_SECRET': secret,
    });
    final config = AppConfig.fromEnvironment(env);
    final secRepo = _PrivacySecurityRepo();
    final authSessionService = AuthSessionService(
      tokenService: JwtTokenService(config.security),
      sessionRepository: _StubSessionRepo(),
    );
    final userRoutes = UserRoutes(
      authSessionService: authSessionService,
      preferencesController: UserPreferencesController(
        UserPreferencesService(
          _InMemoryPrefsRepo(<String, UserPreferencesModel>{}),
        ),
      ),
      securityController: UserSecurityController(
        UserSecurityService(
          repository: secRepo,
          passwordHashService: PasswordHashService(config.security),
        ),
      ),
    );
    final handler = ApiRouter(
      config: config,
      routeRegistry: RouteRegistry(
        healthRoutes: HealthRoutes(
          HealthController(
            config: config,
            databaseHealthCheck: DatabaseHealthCheck(
              MongoConnection.fromConfig(config),
            ),
          ),
        ),
        usersRouter: userRoutes.router,
      ),
    ).buildHandler();

    // Unauthenticated -> 401
    expect(
      (await handler(
        Request(
          'DELETE',
          Uri.parse(
            'http://localhost:8080/api/v1/users/me/privacy/listening-history',
          ),
        ),
      )).statusCode,
      401,
    );

    final aliceJwt = JWT(<String, Object?>{
      'sub': 'usr_alice',
      'sid': 'ses_1',
      'role': 'listener',
    }).sign(SecretKey(secret), expiresIn: const Duration(minutes: 15));

    final clearHistoryRes = await handler(
      Request(
        'DELETE',
        Uri.parse(
          'http://localhost:8080/api/v1/users/me/privacy/listening-history',
        ),
        headers: <String, String>{'authorization': 'Bearer $aliceJwt'},
      ),
    );
    expect(clearHistoryRes.statusCode, 200);
    final histData =
        (jsonDecode(await clearHistoryRes.readAsString()) as Map)['data']
            as Map;
    expect(histData['clearedCount'], 5);
    expect(secRepo.listeningCounts['usr_alice'], 0);
    expect(secRepo.listeningCounts['usr_bob'], 3);

    final clearSearchRes = await handler(
      Request(
        'DELETE',
        Uri.parse(
          'http://localhost:8080/api/v1/users/me/privacy/search-history',
        ),
        headers: <String, String>{'authorization': 'Bearer $aliceJwt'},
      ),
    );
    expect(clearSearchRes.statusCode, 200);
    final searchData =
        (jsonDecode(await clearSearchRes.readAsString()) as Map)['data'] as Map;
    expect(searchData['clearedCount'], 4);
    expect(secRepo.searchCounts['usr_alice'], 0);
    expect(secRepo.searchCounts['usr_bob'], 2);
  });
}
