import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

Future<void> main() async {
  final env = EnvironmentConfig.load();
  final config = AppConfig.fromEnvironment(env);

  final mongoConnection = MongoConnection.fromConfig(config);
  try {
    await mongoConnection.connect();
    print('Connected to MongoDB database "${config.mongodbDatabase}".');
  } catch (e) {
    stderr.writeln(
      'Warning: MongoDB connection unavailable at startup ($e). '
      'Health endpoint will report degraded status until connected.',
    );
  }

  final healthCheck = DatabaseHealthCheck(mongoConnection);
  final healthController = HealthController(
    config: config,
    databaseHealthCheck: healthCheck,
  );

  final jwtTokenService = JwtTokenService(config.security);
  final passwordHashService = PasswordHashService(config.security);
  final sessionRepository = MongoSessionRepository(mongoConnection);
  final authRepository = MongoAuthRepository(mongoConnection);
  final authSessionService = AuthSessionService(
    tokenService: jwtTokenService,
    sessionRepository: sessionRepository,
  );
  final authLoginService = AuthLoginService(
    authRepository: authRepository,
    passwordHashService: passwordHashService,
    jwtTokenService: jwtTokenService,
  );
  final verificationEmailSender = ConfiguredVerificationEmailSender(
    config.email,
  );
  final authRegistrationService = AuthRegistrationService(
    authRepository: authRepository,
    passwordHashService: passwordHashService,
    jwtTokenService: jwtTokenService,
    verificationEmailSender: verificationEmailSender,
  );
  final passwordResetEmailSender = ConfiguredPasswordResetEmailSender(
    config.email,
  );
  final passwordRecoveryService = AuthPasswordRecoveryService(
    authRepository: authRepository,
    passwordHashService: passwordHashService,
    jwtTokenService: jwtTokenService,
    emailSender: passwordResetEmailSender,
  );
  final authRoutes = AuthRoutes(
    sessionService: authSessionService,
    sessionController: AuthSessionController(authSessionService),
    authController: AuthController(
      authLoginService,
      registrationService: authRegistrationService,
      passwordRecoveryService: passwordRecoveryService,
    ),
  );

  final userPreferencesRepository = MongoUserPreferencesRepository(
    mongoConnection,
  );
  final userPreferencesService = UserPreferencesService(
    userPreferencesRepository,
  );
  final userRoutes = UserRoutes(
    authSessionService: authSessionService,
    preferencesController: UserPreferencesController(userPreferencesService),
  );

  final homeDiscoveryRepository = MongoHomeDiscoveryRepository(mongoConnection);
  final homeDiscoveryService = HomeDiscoveryService(homeDiscoveryRepository);
  final homeController = HomeController(
    discoveryService: homeDiscoveryService,
    sessionService: authSessionService,
  );
  final homeRoutes = HomeRoutes(
    sessionService: authSessionService,
    controller: homeController,
  );

  final discoveryRadarRepository = MongoDiscoveryRadarRepository(
    mongoConnection,
  );
  final discoveryRadarService = DiscoveryRadarService(discoveryRadarRepository);
  final soundArchetypesService = SoundArchetypesService(
    discoveryRadarRepository,
  );
  final discoveryRoutes = DiscoveryRoutes(
    homeController: homeController,
    radarController: DiscoveryRadarController(
      radarService: discoveryRadarService,
      sessionService: authSessionService,
    ),
    archetypesController: SoundArchetypesController(
      archetypesService: soundArchetypesService,
      sessionService: authSessionService,
    ),
  );

  final searchRepository = MongoSearchRepository(mongoConnection);
  final searchService = SearchService(
    repository: searchRepository,
    tokenService: jwtTokenService,
  );
  final searchRoutes = SearchRoutes(
    sessionService: authSessionService,
    controller: SearchController(
      searchService: searchService,
      sessionService: authSessionService,
    ),
  );

  final libraryRepository = MongoLibraryRepository(mongoConnection);
  final libraryService = LibraryService(libraryRepository);
  final libraryRoutes = LibraryRoutes(
    sessionService: authSessionService,
    controller: LibraryController(libraryService),
  );

  final gridFsConfig = GridFsConfig.fromAppConfig(config);
  final gridFsService = GridFsService(
    connection: mongoConnection,
    config: gridFsConfig,
  );
  final mediaRepository = MongoGridFsMediaRepository(
    connection: mongoConnection,
    gridFsService: gridFsService,
  );
  final mediaService = MediaService(mediaRepository, config: gridFsConfig);
  final mediaRoutes = MediaRoutes(
    sessionService: authSessionService,
    controller: MediaController(service: mediaService),
  );

  final playlistsRepository = MongoPlaylistsRepository(mongoConnection);
  final playlistsService = PlaylistsService(
    playlistsRepository,
    mediaRepository: mediaRepository,
  );
  final playlistsRoutes = PlaylistsRoutes(
    sessionService: authSessionService,
    controller: PlaylistsController(
      service: playlistsService,
      sessionService: authSessionService,
    ),
  );

  final albumDetailsRepository = MongoAlbumDetailsRepository(mongoConnection);
  final albumDetailsService = AlbumDetailsService(albumDetailsRepository);
  final albumDetailsRoutes = AlbumDetailsRoutes(
    controller: AlbumDetailsController(
      service: albumDetailsService,
      sessionService: authSessionService,
    ),
  );

  final artistProfileRepository = MongoArtistProfileRepository(mongoConnection);
  final artistProfileService = ArtistProfileService(artistProfileRepository);
  final artistProfileRoutes = ArtistProfileRoutes(
    controller: ArtistProfileController(
      service: artistProfileService,
      sessionService: authSessionService,
    ),
  );

  final lyricsRepository = MongoLyricsRepository(mongoConnection);
  final lyricsService = LyricsService(lyricsRepository);
  final lyricsRoutes = LyricsRoutes(
    sessionService: authSessionService,
    controller: LyricsController(
      service: lyricsService,
      sessionService: authSessionService,
    ),
  );

  final routeRegistry = RouteRegistry(
    healthRoutes: HealthRoutes(healthController),
    authRouter: authRoutes.router,
    usersRouter: userRoutes.router,
    homeRouter: homeRoutes.router,
    discoveryRouter: discoveryRoutes.router,
    searchRouter: searchRoutes.router,
    libraryRouter: libraryRoutes.router,
    playlistsRouter: playlistsRoutes.router,
    albumsRouter: albumDetailsRoutes.router,
    artistsRouter: artistProfileRoutes.router,
    mediaRouter: mediaRoutes.router,
    lyricsRouter: lyricsRoutes.router,
  );
  final apiRouter = ApiRouter(config: config, routeRegistry: routeRegistry);

  final server = await shelf_io.serve(
    apiRouter.buildHandler(),
    config.host,
    config.port,
  );

  print(
    'Cadence AI backend listening on http://${server.address.host}:${server.port} '
    '(env: ${config.environment})',
  );

  Future<void> shutdown(ProcessSignal signal) async {
    print('Received $signal, shutting down gracefully...');
    await server.close(force: false);
    await mongoConnection.close();
    exit(0);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
