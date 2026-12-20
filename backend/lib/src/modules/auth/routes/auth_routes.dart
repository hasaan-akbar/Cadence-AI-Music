import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../controllers/auth_controller.dart';
import '../controllers/auth_session_controller.dart';
import '../services/auth_session_service.dart';

/// Route bindings for the authentication module (`/api/v1/auth/*`).
class AuthRoutes {
  const AuthRoutes({
    required this.sessionService,
    required this.sessionController,
    this.authController,
  });

  final AuthSessionService sessionService;
  final AuthSessionController sessionController;
  final AuthController? authController;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    final protectedSessionHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(sessionController.getCurrentSession);

    router.get('/session', protectedSessionHandler);

    if (authController != null) {
      router.post('/register', authController!.register);
      router.post('/verify-email', authController!.verifyEmail);
      router.post('/forgot-password', authController!.forgotPassword);
      router.post('/reset-password', authController!.resetPassword);
      router.post('/login', authController!.login);
      router.post('/refresh', authController!.refresh);

      final protectedLogoutHandler = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(authController!.logout);
      router.post('/logout', protectedLogoutHandler);
    }

    return router;
  }
}
