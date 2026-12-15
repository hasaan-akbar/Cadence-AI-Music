import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/sponsored_audio_controller.dart';

/// Route bindings for `/api/v1/sponsored-audio/*`.
class SponsoredAudioRoutes {
  const SponsoredAudioRoutes({
    required this.sessionService,
    required this.controller,
  });

  final AuthSessionService sessionService;
  final SponsoredAudioController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    router.get('/status', controller.getStatus);
    router.patch(
      '/consent',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.updateConsent),
    );
    router.post(
      '/offers/<campaignId>/save',
      (Request req, String campaignId) => const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((r) => controller.saveOffer(r, campaignId))(req),
    );
    router.delete(
      '/offers/<campaignId>',
      (Request req, String campaignId) => const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((r) => controller.removeOffer(r, campaignId))(req),
    );

    return router;
  }
}
