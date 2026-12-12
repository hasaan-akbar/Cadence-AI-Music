import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/lyrics_controller.dart';

/// Route bindings for Cadence AI Lyrics endpoints mounted at `/api/v1/lyrics`.
class LyricsRoutes {
  const LyricsRoutes({required this.sessionService, required this.controller});

  final AuthSessionService sessionService;
  final LyricsController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    router.get('/tracks/<trackId>/versions', (Request request, String trackId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.listPersonalVersions(req, trackId));
      return guarded(request);
    });

    router.post('/tracks/<trackId>/versions', (
      Request request,
      String trackId,
    ) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.savePersonalVersion(req, trackId));
      return guarded(request);
    });

    router.get('/tracks/<trackId>', controller.getTrackLyrics);

    return router;
  }
}
