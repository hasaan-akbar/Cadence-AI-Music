import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

Future<void> main() async {
  final env = EnvironmentConfig.load();
  final config = AppConfig.fromEnvironment(env);
  config.validateForStartup();
  final jamendoEnv = JamendoEnvironment.fromEnvironment(env);
  if (jamendoEnv.isConfigured || config.isProduction) {
    jamendoEnv.validate(isProduction: config.isProduction);
  } else {
    stderr.writeln(
      'Warning: JAMENDO_CLIENT_ID is not set. Online Jamendo music endpoints '
      'will return 503 until configured in .env.',
    );
  }
  final audiusEnv = AudiusEnvironment.fromEnvironment(env);
  if (audiusEnv.isConfigured) {
    audiusEnv.validate(isProduction: config.isProduction);
  } else {
    stderr.writeln(
      'Warning: AUDIUS_API_KEY is not set. Online Audius music endpoints '
      'will return 503 until configured in .env.',
    );
  }

  final logger = StructuredLogger(sink: stdout.writeln);
  final mongoConnection = MongoConnection.fromConfig(config);
  try {
    await mongoConnection.connect().timeout(const Duration(seconds: 20));
    logger.info(
      'mongodb_connected',
      fields: <String, Object?>{'database': config.resolvedMongoDatabase},
    );
  } catch (e) {
    logger.warn(
      'mongodb_startup_unavailable',
      fields: <String, Object?>{
        'database': config.resolvedMongoDatabase,
        'errorType': e.runtimeType.toString(),
      },
    );
  }

  final healthCheck = DatabaseHealthCheck(mongoConnection);
  late final ConfiguredAssistantAiGateway assistantGateway;
  late final HttpPythonLyricsGateway pythonLyricsGateway;
  late final JamendoService jamendoService;
  late final AudiusService audiusService;
  final healthController = HealthController(
    config: config,
    databaseHealthCheck: healthCheck,
    serviceAvailabilityProvider: () => <String, Object?>{
      'jamendo': jamendoService.availabilityStatus(),
      'audius': audiusService.availabilityStatus(),
      'aiAssistant': assistantGateway.availabilityStatus(),
      'lyricsService': pythonLyricsGateway.availabilityStatus(),
    },
  );

  final jwtTokenService = JwtTokenService(config.security);
  final passwordHashService = PasswordHashService(config.security);
  final sessionRepository = MongoSessionRepository(mongoConnection);
  final authRepository = MongoAuthRepository(mongoConnection);
  final authSessionService = AuthSessionService(
    tokenService: jwtTokenService,
    sessionRepository: sessionRepository,
    verifyActiveSession: true,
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
    controller: MediaController(
      service: mediaService,
      sessionService: authSessionService,
    ),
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
  final assistantConversationRepository = MongoAssistantConversationRepository(
    mongoConnection,
  );
  final assistantConversationManager = ConversationManagerService(
    conversationRepository: assistantConversationRepository,
    messageRepository: assistantRepository,
  );
  final personalizationRepository = MongoPersonalizationRepository(
    mongoConnection,
  );
  final personalizationEngine = PersonalizationEngineService(
    repository: personalizationRepository,
    preferencesRepository: userPreferencesRepository,
  );
  final assistantPreferenceContextService = UserPreferenceContextService(
    preferencesRepository: userPreferencesRepository,
    signalsRepository: assistantConversationRepository,
    personalizationEngine: personalizationEngine,
    config: config.ai,
  );
  final assistantRecommendationService = AiRecommendationService(
    repository: assistantRepository,
    snapshotRepository: assistantConversationRepository,
    config: config.ai,
  );
  assistantGateway = ConfiguredAssistantAiGateway(config: config.ai);
  final assistantService = AssistantService(
    repository: assistantRepository,
    gateway: assistantGateway,
    config: config.ai,
    conversationManager: assistantConversationManager,
    preferenceContextService: assistantPreferenceContextService,
    personalizationEngine: personalizationEngine,
    recommendationService: assistantRecommendationService,
    logSink: stdout.writeln,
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
  final userLyricsRepository = MongoUserLyricsRepository(mongoConnection);
  final userLyricsService = UserLyricsService(userLyricsRepository);
  pythonLyricsGateway = HttpPythonLyricsGateway(
    config: config.lyricsService,
    diagnosticLog: (event, fields) => logger.warn(event, fields: fields),
  );
  final lyricsService = LyricsService(
    lyricsRepository,
    pythonLyricsGateway: pythonLyricsGateway,
  );
  final lyricsRoutes = LyricsRoutes(
    sessionService: authSessionService,
    controller: LyricsController(
      service: lyricsService,
      sessionService: authSessionService,
      userLyricsService: userLyricsService,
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

  jamendoService = JamendoService(environment: jamendoEnv);
  audiusService = AudiusService(environment: audiusEnv);
  final musicController = MusicController(
    jamendoService: jamendoService,
    audiusService: audiusService,
  );
  final musicRoutes = MusicRoutes(controller: musicController);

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
    musicRouter: musicRoutes.router,
  );
  final apiRouter = ApiRouter(
    config: config,
    routeRegistry: routeRegistry,
    logSink: stdout.writeln,
  );

  final server = await shelf_io.serve(
    apiRouter.buildHandler(),
    config.host,
    config.port,
  );
  server.autoCompress = true;

  logger.info(
    'server_started',
    fields: <String, Object?>{
      'host': server.address.host,
      'port': server.port,
      'environment': config.environment,
      'database': config.resolvedMongoDatabase,
      'httpsEnforced': config.security.enforceHttps,
      'aiProvider': config.ai.resolvedProvider,
      'jamendoConfigured': jamendoEnv.isConfigured,
      'audiusConfigured': audiusEnv.isConfigured,
      'lyricsServiceConfigured': config.lyricsService.isConfigured,
    },
  );

  var shuttingDown = false;
  Future<void> shutdown(ProcessSignal signal) async {
    if (shuttingDown) return;
    shuttingDown = true;
    print('Received $signal, shutting down gracefully...');
    var code = 0;
    try {
      // Stop accepting connections and drain in-flight requests; force-close
      // after 10s so the platform's SIGKILL grace period is never exceeded.
      await server
          .close(force: false)
          .timeout(
            const Duration(seconds: 10),
            onTimeout: () => server.close(force: true),
          );
    } catch (e) {
      code = 1;
      stderr.writeln('Error while closing HTTP server: ${e.runtimeType}');
    }
    try {
      jamendoService.close(force: false);
      audiusService.close(force: false);
    } catch (e) {
      stderr.writeln(
        'Error while closing online music HTTP clients: ${e.runtimeType}',
      );
    }
    try {
      assistantGateway.close(force: false);
      pythonLyricsGateway.close(force: false);
    } catch (e) {
      stderr.writeln(
        'Error while closing external service HTTP clients: ${e.runtimeType}',
      );
    }
    try {
      await mongoConnection.close().timeout(const Duration(seconds: 5));
    } catch (e) {
      code = 1;
      stderr.writeln('Error while closing MongoDB: ${e.runtimeType}');
    }
    exit(code);
  }

  ProcessSignal.sigint.watch().listen(shutdown);
  if (!Platform.isWindows) {
    ProcessSignal.sigterm.watch().listen(shutdown);
  }
}
