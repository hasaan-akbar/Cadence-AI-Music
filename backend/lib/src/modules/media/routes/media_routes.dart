import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/media_controller.dart';

/// Route bindings for MongoDB GridFS media endpoints mounted at `/api/v1/media`.
class MediaRoutes {
  const MediaRoutes({required this.sessionService, required this.controller});

  final AuthSessionService sessionService;
  final MediaController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    final uploadHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.uploadMedia);
    router.post('/upload', uploadHandler);

    router.get('/<mediaId>/stream', controller.streamMedia);

    return router;
  }
}
