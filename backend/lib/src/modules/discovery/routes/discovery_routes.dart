import 'package:shelf_router/shelf_router.dart';

import '../../home/controllers/home_controller.dart';
import '../controllers/discovery_radar_controller.dart';
import '../controllers/sound_archetypes_controller.dart';

/// Route bindings for Discovery endpoints mounted at `/api/v1/discovery/*`.
class DiscoveryRoutes {
  const DiscoveryRoutes({
    required this.radarController,
    this.archetypesController,
    this.homeController,
  });

  final DiscoveryRadarController radarController;
  final SoundArchetypesController? archetypesController;
  final HomeController? homeController;

  Router get router {
    final router = Router();
    if (homeController != null) {
      router.get(
        '/recommendations',
        homeController!.getDiscoveryRecommendations,
      );
    }
    router.get('/radar', radarController.getDiscoveryRadar);
    if (archetypesController != null) {
      router.get('/archetypes', archetypesController!.getSoundArchetypes);
    }
    return router;
  }
}
