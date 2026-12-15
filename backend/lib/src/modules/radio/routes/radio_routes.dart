import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/radio_controller.dart';

/// Route bindings for Cadence AI Radio endpoints mounted at `/api/v1/radio`.
class RadioRoutes {
  const RadioRoutes({required this.sessionService, required this.controller});

  final AuthSessionService sessionService;
  final RadioController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    Handler guard(Handler handler) {
      return const Pipeline().addMiddleware(authGuard).addHandler(handler);
    }

    router.get('/stations', controller.listStations);
    router.post('/stations', guard(controller.createCustomStation));
    router.get('/stations/<stationId>', controller.getStationDetails);
    router.delete('/stations/<stationId>', (Request request, String stationId) {
      return guard((req) => controller.deleteCustomStation(req, stationId))(
        request,
      );
    });

    return router;
  }
}
