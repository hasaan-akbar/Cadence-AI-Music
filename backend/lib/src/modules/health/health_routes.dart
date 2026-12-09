import 'package:shelf_router/shelf_router.dart';

import 'health_controller.dart';

/// Route bindings for the health-check module.
class HealthRoutes {
  const HealthRoutes(this._controller);

  final HealthController _controller;

  Router get router {
    final router = Router();
    router.get('/', _controller.getHealth);
    return router;
  }
}
