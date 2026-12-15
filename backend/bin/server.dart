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

  final subscriptionsRepository = MongoSubscriptionsRepository(mongoConnection);
  final subscriptionsService = SubscriptionsService(
    subscriptionsRepository,
    paymentProviderName: env.getOptional('PAYMENT_PROVIDER'),
    paymentWebhookSecret: env.getOptional('PAYMENT_WEBHOOK_SECRET'),
  );
  final subscriptionsRoutes = SubscriptionsRoutes(
    sessionService: authSessionService,
    controller: SubscriptionsController(
      service: subscriptionsService,
      sessionService: authSessionService,
    ),
  );

  final sponsoredAudioRepository = MongoSponsoredAudioRepository(
    mongoConnection,
  );
  final sponsoredAudioService = SponsoredAudioService(
    repository: sponsoredAudioRepository,
    subscriptionsService: subscriptionsService,
    adProviderName: env.getOptional('AD_PROVIDER'),
  );
  final sponsoredAudioRoutes = SponsoredAudioRoutes(
    sessionService: authSessionService,
    controller: SponsoredAudioController(
      service: sponsoredAudioService,
      sessionService: authSessionService,
    ),
  );

  final socialSyncRepository = MongoSocialSyncRepository(mongoConnection);
  final socialSyncService = SocialSyncService(socialSyncRepository);
  final socialSyncRoutes = SocialSyncRoutes(
    sessionService: authSessionService,
    controller: SocialSyncController(socialSyncService),
  );

  final userPreferencesRepository = MongoUserPreferencesRepository(
    mongoConnection,
  );
  final userPreferencesService = UserPreferencesService(
    userPreferencesRepository,
    entitlementService: subscriptionsService,
  );
  final userProfileRepository = MongoUserProfileRepository(mongoConnection);
  final userProfileService = UserProfileService(
    userProfileRepository,
    mediaRepository: mediaRepository,
  );
  final userSecurityRepository = MongoUserSecurityRepository(mongoConnection);
  final userSecurityService = UserSecurityService(
    repository: userSecurityRepository,
    passwordHashService: passwordHashService,
  );
  final userRoutes = UserRoutes(
    authSessionService: authSessionService,
    preferencesController: UserPreferencesController(userPreferencesService),
    profileController: UserProfileController(userProfileService),
    securityController: UserSecurityController(userSecurityService),
  );

  final homeDiscoveryRepository = MongoHomeDiscoveryRepository(mongoConnection);
  final homeDiscoveryService = HomeDiscoveryService(
    homeDiscoveryRepository,
    preferencesRepository: userPreferencesRepository,
  );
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
    preferencesRepository: userPreferencesRepository,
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

  final assistantRepository = MongoAssistantRepository(mongoConnection);
  final assistantGateway = ConfiguredAssistantAiGateway(config: config.ai);
  final assistantService = AssistantService(
    repository: assistantRepository,
    gateway: assistantGateway,
    config: config.ai,
  );
  final assistantRoutes = AssistantRoutes(
    sessionService: authSessionService,
    controller: AssistantController(service: assistantService),
  );

  final playlistsRepository = MongoPlaylistsRepository(mongoConnection);
  final playlistsService = PlaylistsService(
    playlistsRepository,
    mediaRepository: mediaRepository,
  );
  final aiProposalRepository = MongoAiPlaylistProposalRepository(
    mongoConnection,
  );
  final aiProposalService = AiPlaylistProposalService(
    repository: aiProposalRepository,
    gateway: assistantGateway,
    config: config.ai,
  );
  final playlistsRoutes = PlaylistsRoutes(
    sessionService: authSessionService,
    controller: PlaylistsController(
      service: playlistsService,
      sessionService: authSessionService,
      proposalService: aiProposalService,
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

  final radioRepository = MongoRadioRepository(mongoConnection);
  final radioService = RadioService(radioRepository);
  final radioRoutes = RadioRoutes(
    sessionService: authSessionService,
    controller: RadioController(
      service: radioService,
      sessionService: authSessionService,
    ),
  );

  final studioRepository = MongoStudioRepository(mongoConnection);
  final studioGateway = ConfiguredStudioAiGateway(config: config.ai);
  final studioService = StudioService(
    repository: studioRepository,
    gateway: studioGateway,
    mediaRepository: mediaRepository,
    entitlementService: subscriptionsService,
    config: config.ai,
  );
  final studioRoutes = StudioRoutes(
    sessionService: authSessionService,
    controller: StudioController(
      service: studioService,
      sessionService: authSessionService,
    ),
  );

  final downloadsRepository = MongoDownloadsRepository(mongoConnection);
  final downloadsService = DownloadsService(downloadsRepository);
  final downloadsRoutes = DownloadsRoutes(
    sessionService: authSessionService,
    controller: DownloadsController(downloadsService),
  );

  final insightsRepository = MongoInsightsRepository(mongoConnection);
  final insightsService = InsightsService(insightsRepository);
  final insightsRoutes = InsightsRoutes(
    sessionService: authSessionService,
    controller: InsightsController(insightsService),
  );

  final notificationsRepository = MongoNotificationsRepository(mongoConnection);
  final notificationsService = NotificationsService(notificationsRepository);
  final notificationsRoutes = NotificationsRoutes(
    sessionService: authSessionService,
    controller: NotificationsController(notificationsService),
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
    assistantRouter: assistantRoutes.router,
    radioRouter: radioRoutes.router,
    studioRouter: studioRoutes.router,
    downloadsRouter: downloadsRoutes.router,
    insightsRouter: insightsRoutes.router,
    notificationsRouter: notificationsRoutes.router,
    subscriptionsRouter: subscriptionsRoutes.router,
    sponsoredAudioRouter: sponsoredAudioRoutes.router,
    socialSyncRouter: socialSyncRoutes.router,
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
