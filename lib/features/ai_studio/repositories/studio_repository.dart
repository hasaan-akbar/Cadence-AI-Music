import '../models/studio_settings_model.dart';
import '../services/ai_studio_service.dart';

/// Repository coordinating Cadence AI Studio overview, real audio synthesis,
/// stem isolation, and persisted task history.
class StudioRepository {
  StudioRepository({AiStudioService? service})
    : _service = service ?? AiStudioService();

  final AiStudioService _service;

  Future<StudioOverviewPayload> fetchOverview({String? accessToken}) async {
    final response = await _service.fetchOverview(accessToken: accessToken);
    return StudioOverviewPayload.fromMap(_extractData(response));
  }

  Future<StudioTaskModel> runSynthesis(
    StudioSettingsModel settings, {
    String? accessToken,
    String? idempotencyKey,
  }) async {
    final response = await _service.synthesizeAudio(
      settings.toMap(),
      accessToken: accessToken,
      idempotencyKey: idempotencyKey,
    );
    final data = _extractData(response);
    final rawTask = data['task'];
    if (rawTask is Map) {
      return StudioTaskModel.fromMap(Map<String, dynamic>.from(rawTask));
    }
    return StudioTaskModel.fromMap(data);
  }

  Future<StudioTaskModel> separateStems(
    String? trackId, {
    String? prompt,
    StudioSettingsModel? settings,
    String? accessToken,
    String? idempotencyKey,
  }) async {
    final response = await _service.isolateStems(
      trackId,
      prompt: prompt,
      selectedStems: settings?.selectedStems,
      bpm: settings?.bpm,
      musicalKey: settings?.musicalKey,
      durationSeconds: settings?.durationSeconds,
      coherence: settings?.coherence,
      stemLevels: settings != null
          ? <String, double>{
              'vocals': settings.vocalsVolume,
              'drums': settings.drumsVolume,
              'bass': settings.bassVolume,
              'other': settings.otherVolume,
            }
          : null,
      accessToken: accessToken,
      idempotencyKey: idempotencyKey,
    );
    final data = _extractData(response);
    final rawTask = data['task'];
    if (rawTask is Map) {
      return StudioTaskModel.fromMap(Map<String, dynamic>.from(rawTask));
    }
    return StudioTaskModel.fromMap(data);
  }

  Future<StudioTaskModel> fetchTask({
    required String taskId,
    required String accessToken,
  }) async {
    final response = await _service.fetchTask(
      taskId: taskId,
      accessToken: accessToken,
    );
    final data = _extractData(response);
    final rawTask = data['task'];
    if (rawTask is Map) {
      return StudioTaskModel.fromMap(Map<String, dynamic>.from(rawTask));
    }
    return StudioTaskModel.fromMap(data);
  }

  Future<StudioTaskModel> cancelTask({
    required String taskId,
    required String accessToken,
  }) async {
    final response = await _service.cancelTask(
      taskId: taskId,
      accessToken: accessToken,
    );
    final data = _extractData(response);
    final rawTask = data['task'];
    if (rawTask is Map) {
      return StudioTaskModel.fromMap(Map<String, dynamic>.from(rawTask));
    }
    return StudioTaskModel.fromMap(data);
  }

  Future<void> deleteTask({
    required String taskId,
    required String accessToken,
  }) async {
    await _service.deleteTask(taskId: taskId, accessToken: accessToken);
  }

  Map<String, dynamic> _extractData(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    return response;
  }
}
