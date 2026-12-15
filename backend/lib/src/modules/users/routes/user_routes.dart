import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/user_preferences_controller.dart';
import '../controllers/user_profile_controller.dart';
import '../controllers/user_security_controller.dart';

/// Route bindings for the users module (`/api/v1/users/*`).
class UserRoutes {
  const UserRoutes({
    required this.authSessionService,
    required this.preferencesController,
    this.profileController,
    this.securityController,
  });

  final AuthSessionService authSessionService;
  final UserPreferencesController preferencesController;
  final UserProfileController? profileController;
  final UserSecurityController? securityController;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: authSessionService.verifyBearerToken,
    );

    if (profileController != null) {
      final getProfileHandler = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(profileController!.getMyProfile);
      final patchProfileHandler = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(profileController!.updateMyProfile);

      router.get('/me', getProfileHandler);
      router.patch('/me', patchProfileHandler);
    }

    if (securityController != null) {
      final sec = securityController!;
      router.get(
        '/me/security',
        const Pipeline()
            .addMiddleware(authGuard)
            .addHandler(sec.getSecurityOverview),
      );
      router.post(
        '/me/security/change-password',
        const Pipeline()
            .addMiddleware(authGuard)
            .addHandler(sec.changePassword),
      );
      router.post(
        '/me/security/sessions/revoke-others',
        const Pipeline()
            .addMiddleware(authGuard)
            .addHandler(sec.revokeOtherSessions),
      );
      router.delete(
        '/me/security/sessions/<sessionId>',
        (Request req, String sessionId) => const Pipeline()
            .addMiddleware(authGuard)
            .addHandler((r) => sec.revokeSession(r, sessionId))(req),
      );
      router.get(
        '/me/security/export',
        const Pipeline()
            .addMiddleware(authGuard)
            .addHandler(sec.exportAccountData),
      );
      router.delete(
        '/me/security/account',
        const Pipeline().addMiddleware(authGuard).addHandler(sec.deleteAccount),
      );
      router.delete(
        '/me/privacy/listening-history',
        const Pipeline()
            .addMiddleware(authGuard)
            .addHandler(sec.clearListeningHistory),
      );
      router.delete(
        '/me/privacy/search-history',
        const Pipeline()
            .addMiddleware(authGuard)
            .addHandler(sec.clearSearchHistory),
      );
    }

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
