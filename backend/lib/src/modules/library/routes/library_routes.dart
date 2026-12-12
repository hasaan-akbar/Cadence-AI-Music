import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/library_controller.dart';

/// Route bindings for strictly authenticated Personal Library endpoints
/// mounted at `/api/v1/library/*`.
class LibraryRoutes {
  const LibraryRoutes({required this.sessionService, required this.controller});

  final AuthSessionService sessionService;
  final LibraryController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    final getLibraryHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.getMyLibrary);
    router.get('/', getLibraryHandler);

    final getLikedSongsHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.getLikedSongs);
    router.get('/liked', getLikedSongsHandler);

    router.post('/liked/<trackId>', (Request request, String trackId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.likeTrack(req, trackId));
      return guarded(request);
    });

    router.delete('/liked/<trackId>', (Request request, String trackId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.unlikeTrack(req, trackId));
      return guarded(request);
    });

    final getSavedAlbumsHandler = const Pipeline()
        .addMiddleware(authGuard)
        .addHandler(controller.getSavedAlbums);
    router.get('/albums', getSavedAlbumsHandler);

    router.post('/albums/<albumId>', (Request request, String albumId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.saveAlbum(req, albumId));
      return guarded(request);
    });

    router.delete('/albums/<albumId>', (Request request, String albumId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.unsaveAlbum(req, albumId));
      return guarded(request);
    });

    router.post('/albums/<albumId>/save', (Request request, String albumId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.toggleSavedAlbum(req, albumId));
      return guarded(request);
    });

    router.post('/artists/<artistId>/follow', (
      Request request,
      String artistId,
    ) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.toggleFollowedArtist(req, artistId));
      return guarded(request);
    });

    return router;
  }
}
