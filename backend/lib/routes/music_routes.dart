import 'package:shelf_router/shelf_router.dart';

import '../features/music/controllers/music_controller.dart';

/// Registers online music discovery and streaming endpoints under `/api/v1/music`.
///
/// Exposed routes:
/// - `GET /api/v1/music/online/search`
/// - `GET /api/v1/music/online/trending`
/// - `GET /api/v1/music/online/track/<id>`
/// - `GET /api/v1/music/online/genres`
class MusicRoutes {
  const MusicRoutes({required MusicController controller})
    : _controller = controller;

  final MusicController _controller;

  Router get router {
    final router = Router();
    router.get('/online/search', _controller.searchOnlineMusic);
    router.get('/online/trending', _controller.getTrendingOnlineMusic);
    router.get('/online/track/<id>', _controller.getOnlineTrackDetails);
    router.get('/online/genres', _controller.getOnlineGenres);
    return router;
  }
}
