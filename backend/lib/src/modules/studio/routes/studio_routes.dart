import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/studio_controller.dart';

/// Route bindings for Cadence AI Studio endpoints mounted at `/api/v1/studio`.
class StudioRoutes {
  const StudioRoutes({required this.sessionService, required this.controller});

  final AuthSessionService sessionService;
  final StudioController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    Handler guard(Handler handler) {
      return const Pipeline().addMiddleware(authGuard).addHandler(handler);
    }

    router.get('/overview', controller.getOverview);
    router.get('/tasks', guard(controller.listTasks));
    router.get('/tasks/<taskId>', (Request request, String taskId) {
      return guard((req) => controller.getTask(req, taskId))(request);
    });
    router.post('/synthesize', guard(controller.synthesize));
    router.post('/stems', guard(controller.isolateStems));
    router.post('/tasks/<taskId>/cancel', (Request request, String taskId) {
      return guard((req) => controller.cancelTask(req, taskId))(request);
    });
    router.delete('/tasks/<taskId>', (Request request, String taskId) {
      return guard((req) => controller.deleteTask(req, taskId))(request);
    });

    return router;
  }
}
