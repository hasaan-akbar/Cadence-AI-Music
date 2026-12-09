import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/home_controller.dart';

/// Route bindings for Home / Music Discovery (`/api/v1/home/*`).
class HomeRoutes {
  const HomeRoutes({required this.sessionService, required this.controller});

  final AuthSessionService sessionService;
  final HomeController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    // Supports optional Bearer authentication (guest or personalized feed).
    router.get('/feed', controller.getHomeFeed);

    final recordPlayHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.recordRecentlyPlayed);
    router.post('/recently-played', recordPlayHandler);

    router.post('/tracks/<trackId>/like', (Request request, String trackId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.toggleTrackLike(req, trackId));
      return guarded(request);
    });

    return router;
  }

  /// Router mounted at `/api/v1/discovery/*` reusing the canonical home
  /// discovery controller and MongoDB collections.
  Router get discoveryRouter {
    final router = Router();
    router.get('/recommendations', controller.getDiscoveryRecommendations);
    return router;
  }
}
