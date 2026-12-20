import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'health_controller.dart';

/// Route bindings for the health-check module.
class HealthRoutes {
  const HealthRoutes(this._controller);

  final HealthController _controller;

  /// Liveness handler (`GET /health`): process is up; never touches MongoDB.
  Future<Response> liveness(Request request) => _controller.getLiveness(request);

  /// Readiness handler (`GET /ready`): 200 only when MongoDB responds to ping.
  Future<Response> readiness(Request request) =>
      _controller.getReadiness(request);

  Router get router {
    final router = Router();
    router.get('/', _controller.getHealth);
    return router;
  }
}
