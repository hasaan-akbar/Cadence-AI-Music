import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/assistant_controller.dart';

/// Route bindings for Cadence AI Assistant endpoints mounted at
/// `/api/v1/assistant`.
///
/// Every route is protected by [authenticationMiddleware] to enforce user-owned
/// conversation privacy and server-side quotas (SRS §11.2, FR-SEC-01, BR-001).
class AssistantRoutes {
  const AssistantRoutes({
    required this.sessionService,
    required this.controller,
  });

  final AuthSessionService sessionService;
  final AssistantController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    Handler guard(Handler handler) {
      return const Pipeline().addMiddleware(authGuard).addHandler(handler);
    }

    router.get('/messages', guard(controller.getHistory));
    router.post('/messages', guard(controller.sendMessage));
    router.delete('/messages', guard(controller.clearHistory));
    router.delete('/messages/<messageId>', (Request request, String messageId) {
      return guard((req) => controller.deleteMessage(req, messageId))(request);
    });

    router.get('/conversations', guard(controller.listConversations));
    router.post('/conversations', guard(controller.createConversation));
    router.get('/conversations/<conversationId>', (
      Request request,
      String conversationId,
    ) {
      return guard((req) => controller.getConversation(req, conversationId))(
        request,
      );
    });
    router.patch('/conversations/<conversationId>', (
      Request request,
      String conversationId,
    ) {
      return guard((req) => controller.updateConversation(req, conversationId))(
        request,
      );
    });
    router.delete('/conversations/<conversationId>', (
      Request request,
      String conversationId,
    ) {
      return guard((req) => controller.deleteConversation(req, conversationId))(
        request,
      );
    });

    router.post('/recommendations', guard(controller.getRecommendations));
    router.get(
      '/recommendations/feed',
      guard(controller.getRecommendationFeed),
    );
    router.get(
      '/recommendations/mood-activity',
      guard(controller.getMoodActivityDiscovery),
    );
    router.get('/recommendations/similar/<trackId>', (
      Request request,
      String trackId,
    ) {
      return guard((req) => controller.getSimilarTracks(req, trackId))(request);
    });

    router.post(
      '/personalization/events',
      guard(controller.recordPersonalizationEvents),
    );
    router.get(
      '/personalization/profile',
      guard(controller.getUserMusicProfile),
    );
    router.get(
      '/personalization/insights',
      guard(controller.getPersonalMusicInsights),
    );
    router.delete(
      '/personalization/history',
      guard(controller.clearPersonalizationHistory),
    );

    return router;
  }
}
