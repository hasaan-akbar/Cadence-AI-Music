import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/user_preferences_controller.dart';

/// Route bindings for the users module (`/api/v1/users/*`).
class UserRoutes {
  const UserRoutes({
    required this.authSessionService,
    required this.preferencesController,
  });

  final AuthSessionService authSessionService;
  final UserPreferencesController preferencesController;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: authSessionService.verifyBearerToken,
    );

    final getHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(preferencesController.getMyPreferences);
    final patchHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(preferencesController.updateMyPreferences);

    router.get('/me/preferences', getHandler);
    router.patch('/me/preferences', patchHandler);
    return router;
  }
}
