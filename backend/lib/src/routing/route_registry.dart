import 'package:shelf_router/shelf_router.dart';

import '../modules/health/health_routes.dart';
import '../shared/constants/api_constants.dart';
import '../shared/exceptions/api_exception.dart';

/// Mounts feature module routers under the versioned API prefix.
class RouteRegistry {
  const RouteRegistry({
    required this.healthRoutes,
    this.authRouter,
    this.usersRouter,
    this.homeRouter,
    this.discoveryRouter,
    this.searchRouter,
    this.libraryRouter,
    this.playlistsRouter,
    this.albumsRouter,
    this.artistsRouter,
    this.mediaRouter,
    this.lyricsRouter,
  });

  final HealthRoutes healthRoutes;
  final Router? authRouter;
  final Router? usersRouter;
  final Router? homeRouter;
  final Router? discoveryRouter;
  final Router? searchRouter;
  final Router? libraryRouter;
  final Router? playlistsRouter;
  final Router? albumsRouter;
  final Router? artistsRouter;
  final Router? mediaRouter;
  final Router? lyricsRouter;

  Router buildRouter() {
    final root = Router();
    const prefix = BackendApiConstants.apiPrefix;

    root.mount('$prefix/health', healthRoutes.router.call);

    if (authRouter != null) {
      root.mount('$prefix/auth', authRouter!.call);
    }
    if (usersRouter != null) {
      root.mount('$prefix/users', usersRouter!.call);
    }
    if (homeRouter != null) {
      root.mount('$prefix/home', homeRouter!.call);
    }
    if (discoveryRouter != null) {
      root.mount('$prefix/discovery', discoveryRouter!.call);
    }
    if (searchRouter != null) {
      root.mount('$prefix/search', searchRouter!.call);
    }
    if (libraryRouter != null) {
      root.mount('$prefix/library', libraryRouter!.call);
    }
    if (playlistsRouter != null) {
      root.mount('$prefix/playlists', playlistsRouter!.call);
    }
    if (albumsRouter != null) {
      root.mount('$prefix/albums', albumsRouter!.call);
    }
    if (artistsRouter != null) {
      root.mount('$prefix/artists', artistsRouter!.call);
    }
    if (mediaRouter != null) {
      root.mount('$prefix/media', mediaRouter!.call);
    }
    if (lyricsRouter != null) {
      root.mount('$prefix/lyrics', lyricsRouter!.call);
    }

    root.all('/<ignored|.*>', (_) {
      throw const NotFoundException('Endpoint not found.');
    });

    return root;
  }
}
