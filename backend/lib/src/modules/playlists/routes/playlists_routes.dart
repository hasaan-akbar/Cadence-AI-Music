import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/playlists_controller.dart';

/// Route bindings for Cadence AI Playlists Hub and Playlist Details endpoints
/// mounted at `/api/v1/playlists`.
class PlaylistsRoutes {
  const PlaylistsRoutes({
    required this.sessionService,
    required this.controller,
  });

  final AuthSessionService sessionService;
  final PlaylistsController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    // Optional Bearer auth: guests browse public curated playlists; signed-in
    // users receive their personal playlists + curated playlists.
    router.get('/', controller.getPlaylistsHub);

    final createHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.createPlaylist);
    router.post('/', createHandler);

    // AI playlist proposal generation (SRS §11.2, FR-PL-04, BR-013) —
    // registered before `/<playlistId>` catchers.
    final proposalHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.generateAiProposal);
    router.post('/ai-proposals', proposalHandler);

    // Sub-resource track endpoints registered before `/<playlistId>` catchers.
    router.post('/<playlistId>/tracks', (Request request, String playlistId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.addTrackToPlaylist(req, playlistId));
      return guarded(request);
    });

    router.delete('/<playlistId>/tracks/<trackId>', (
      Request request,
      String playlistId,
      String trackId,
    ) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(
            (req) =>
                controller.removeTrackFromPlaylist(req, playlistId, trackId),
          );
      return guarded(request);
    });

    // Optional Bearer auth: public playlists open to guests; private playlists
    // strictly owner-scoped (401 guest / 403 non-owner).
    router.get('/<playlistId>', controller.getPlaylistDetails);

    router.patch('/<playlistId>', (Request request, String playlistId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.updatePlaylist(req, playlistId));
      return guarded(request);
    });

    router.delete('/<playlistId>', (Request request, String playlistId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.deletePlaylist(req, playlistId));
      return guarded(request);
    });

    return router;
  }
}
