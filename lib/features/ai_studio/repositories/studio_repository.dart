import '../models/studio_settings_model.dart';
import '../services/ai_studio_service.dart';

/// Repository coordinating AI Studio audio synthesis and stem operations.
class StudioRepository {
  StudioRepository({AiStudioService? service})
    : _service = service ?? AiStudioService();

  final AiStudioService _service;

  Future<Map<String, dynamic>> runSynthesis(StudioSettingsModel settings) {
    return _service.synthesizeAudio(settings.toMap());
  }

  Future<Map<String, dynamic>> separateStems(String trackId) {
    return _service.isolateStems(trackId);
  }
}
