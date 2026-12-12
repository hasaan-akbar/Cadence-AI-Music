import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import '../controllers/artist_profile_controller.dart';

/// Route bindings for `/api/v1/artists/*`.
class ArtistProfileRoutes {
  const ArtistProfileRoutes({required this.controller});

  final ArtistProfileController controller;

  Router get router {
    final router = Router();
    router.get('/<artistId>/discography', (Request request, String artistId) {
      return controller.getArtistDiscography(request, artistId);
    });
    router.get('/<artistId>', (Request request, String artistId) {
      return controller.getArtistProfile(request, artistId);
    });
    return router;
  }
}
