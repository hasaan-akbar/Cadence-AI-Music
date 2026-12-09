import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/search_controller.dart';

/// Route bindings for Search & Explore (`/api/v1/search/*`).
class SearchRoutes {
  const SearchRoutes({required this.sessionService, required this.controller});

  final AuthSessionService sessionService;
  final SearchController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    // Optional auth: guest or personalized search & explore.
    router.get('/', controller.queryCatalog);
    router.get('/explore', controller.getExplore);

    // Strict auth: user-owned recent search history.
    router.get(
      '/recent',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.getRecentSearches),
    );
    router.post(
      '/recent',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.saveRecentSearch),
    );
    router.delete(
      '/recent',
      const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.clearRecentSearches),
    );
    router.delete('/recent/<searchId>', (Request request, String searchId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.deleteRecentSearch(req, searchId));
      return guarded(request);
    });

    return router;
  }
}
