import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/insights_controller.dart';

/// Route bindings for strictly authenticated Listening Insights endpoints
/// mounted at `/api/v1/insights`.
class InsightsRoutes {
  const InsightsRoutes({
    required this.sessionService,
    required this.controller,
  });

  final AuthSessionService sessionService;
  final InsightsController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    final getHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.getMyInsights);
    router.get('/', getHandler);

    final exportHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.exportMyInsights);
    router.get('/export', exportHandler);

    return router;
  }
}
