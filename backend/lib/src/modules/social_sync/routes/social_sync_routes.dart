import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/social_sync_controller.dart';

/// Route bindings for `/api/v1/social-sync/*` (strictly authenticated).
class SocialSyncRoutes {
  const SocialSyncRoutes({
    required this.sessionService,
    required this.controller,
  });

  final AuthSessionService sessionService;
  final SocialSyncController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    router.get(
      '/overview',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.getOverview),
    );
    router.post(
      '/sessions',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.createSession),
    );
    router.post(
      '/sessions/join',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.joinSession),
    );
    router.get(
      '/sessions/<sessionId>',
      (Request req, String sessionId) => const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((r) => controller.getSession(r, sessionId))(req),
    );
    router.patch(
      '/sessions/<sessionId>/playback',
      (Request req, String sessionId) => const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((r) => controller.updatePlayback(r, sessionId))(req),
    );
    router.post(
      '/sessions/<sessionId>/leave',
      (Request req, String sessionId) => const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((r) => controller.leaveSession(r, sessionId))(req),
    );
    router.delete(
      '/sessions/<sessionId>',
      (Request req, String sessionId) => const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((r) => controller.endSession(r, sessionId))(req),
    );

    return router;
  }
}
