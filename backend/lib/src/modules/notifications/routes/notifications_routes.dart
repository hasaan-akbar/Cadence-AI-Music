import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/notifications_controller.dart';

/// Route bindings for `/api/v1/notifications/*` (strictly authenticated).
class NotificationsRoutes {
  const NotificationsRoutes({
    required this.sessionService,
    required this.controller,
  });

  final AuthSessionService sessionService;
  final NotificationsController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    router.get(
      '/',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.listNotifications),
    );
    router.delete(
      '/',
      const Pipeline().addMiddleware(authGuard).addHandler(controller.clearAll),
    );
    router.post(
      '/read-all',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.markAllAsRead),
    );
    router.get(
      '/preferences',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.getPreferences),
    );
    router.patch(
      '/preferences',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.updatePreferences),
    );
    router.patch(
      '/<notificationId>/read',
      (Request req, String notificationId) => const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((r) => controller.markAsRead(r, notificationId))(req),
    );
    router.delete(
      '/<notificationId>',
      (Request req, String notificationId) => const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(
            (r) => controller.deleteNotification(r, notificationId),
          )(req),
    );

    return router;
  }
}
