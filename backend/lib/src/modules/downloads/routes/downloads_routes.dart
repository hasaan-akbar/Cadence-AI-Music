import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/downloads_controller.dart';

/// Route bindings for strictly authenticated offline download metadata and sync
/// endpoints mounted at `/api/v1/downloads`.
class DownloadsRoutes {
  const DownloadsRoutes({
    required this.sessionService,
    required this.controller,
  });

  final AuthSessionService sessionService;
  final DownloadsController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    final listHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.listDownloads);
    router.get('/', listHandler);

    final registerHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.registerDownload);
    router.post('/', registerHandler);

    final clearHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.clearDownloads);
    router.delete('/', clearHandler);

    router.patch('/<trackId>', (Request request, String trackId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.updateDownload(req, trackId));
      return guarded(request);
    });

    router.delete('/<trackId>', (Request request, String trackId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.removeDownload(req, trackId));
      return guarded(request);
    });

    return router;
  }
}
