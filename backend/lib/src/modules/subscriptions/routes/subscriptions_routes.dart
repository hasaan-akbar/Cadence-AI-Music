import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/subscriptions_controller.dart';

/// Route bindings for `/api/v1/subscriptions/*`.
class SubscriptionsRoutes {
  const SubscriptionsRoutes({
    required this.sessionService,
    required this.controller,
  });

  final AuthSessionService sessionService;
  final SubscriptionsController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    router.get('/plans', controller.listPlans);
    router.get(
      '/me',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.getCurrentSubscription),
    );
    router.get(
      '/entitlements/check',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.checkEntitlement),
    );
    router.post(
      '/trial',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.startTrial),
    );
    router.post(
      '/cancel',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.cancelSubscription),
    );
    router.post(
      '/checkout',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.createCheckoutIntent),
    );
    router.get(
      '/transactions',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.listTransactions),
    );
    router.post('/webhook', controller.handlePaymentWebhook);

    return router;
  }
}
