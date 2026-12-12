import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../controllers/album_details_controller.dart';

/// Route bindings for `/api/v1/albums/*`.
class AlbumDetailsRoutes {
  const AlbumDetailsRoutes({required this.controller});

  final AlbumDetailsController controller;

  Router get router {
    final router = Router();
    router.get('/<albumId>', (Request request, String albumId) {
      return controller.getAlbumDetails(request, albumId);
    });
    return router;
  }
}
