import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../auth/services/auth_session_service.dart';
import '../controllers/lyrics_controller.dart';

/// Route bindings for Cadence AI Lyrics endpoints mounted at `/api/v1/lyrics`.
class LyricsRoutes {
  const LyricsRoutes({required this.sessionService, required this.controller});

  final AuthSessionService sessionService;
  final LyricsController controller;

  Router get router {
    final router = Router();
    final authGuard = authenticationMiddleware(
      verifyToken: sessionService.verifyBearerToken,
    );

    router.post('/translate', (Request request) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.translateLyrics);
      return guarded(request);
    });

    router.post('/transliterate', (Request request) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.transliterateLyrics);
      return guarded(request);
    });

    router.post('/generate', (Request request) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.generateLyrics);
      return guarded(request);
    });

    router.post('/identify', (Request request) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.identifyLyrics);
      return guarded(request);
    });

    router.put('/tracks/<trackId>/versions/<lyricsId>', (
      Request request,
      String trackId,
      String lyricsId,
    ) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(
            (req) => controller.updatePersonalVersion(req, trackId, lyricsId),
          );
      return guarded(request);
    });

    router.patch('/tracks/<trackId>/versions/<lyricsId>', (
      Request request,
      String trackId,
      String lyricsId,
    ) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(
            (req) => controller.renamePersonalVersion(req, trackId, lyricsId),
          );
      return guarded(request);
    });

    router.delete('/tracks/<trackId>/versions/<lyricsId>', (
      Request request,
      String trackId,
      String lyricsId,
    ) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(
            (req) => controller.deletePersonalVersion(req, trackId, lyricsId),
          );
      return guarded(request);
    });

    router.get('/tracks/<trackId>/versions', (Request request, String trackId) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.listPersonalVersions(req, trackId));
      return guarded(request);
    });

    router.post('/tracks/<trackId>/versions', (
      Request request,
      String trackId,
    ) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.savePersonalVersion(req, trackId));
      return guarded(request);
    });

    router.get('/tracks/<trackId>/variants', controller.listTrackVariants);

    router.get('/tracks/<trackId>', controller.getTrackLyrics);

    // Stage 6: Personal Lyrics Library & Editor Persistence (`/api/v1/lyrics`)
    // Mounted after static routes so `/transliterate`, `/generate`, `/identify`,
    // and `/tracks/...` are never matched as `<id>`.
    router.post('/', (Request request) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.createUserLyrics);
      return guarded(request);
    });

    router.get('/', (Request request) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler(controller.listUserLyrics);
      return guarded(request);
    });

    router.patch('/<id>/favorite', (Request request, String id) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.updateUserLyricsFavorite(req, id));
      return guarded(request);
    });

    router.get('/<id>', (Request request, String id) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.getUserLyricsById(req, id));
      return guarded(request);
    });

    router.put('/<id>', (Request request, String id) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.updateUserLyrics(req, id));
      return guarded(request);
    });

    router.delete('/<id>', (Request request, String id) {
      final guarded = const Pipeline()
          .addMiddleware(authGuard)
          .addHandler((req) => controller.deleteUserLyrics(req, id));
      return guarded(request);
    });

    return router;
  }
}
