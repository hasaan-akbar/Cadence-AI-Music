import '../models/radio_station_model.dart';
import '../services/ai_radio_service.dart';

/// Repository coordinating AI Radio station listings, playable station track
/// queues, and owner-scoped custom station mutations with the Dart backend.
class RadioRepository {
  RadioRepository({AiRadioService? service})
    : _service = service ?? AiRadioService();

  final AiRadioService _service;

  Future<RadioStationsHubPayload> fetchStationsHub({
    String category = 'all',
    String? query,
    String? accessToken,
  }) async {
    final raw = await _service.fetchStations(
      category: category,
      query: query,
      accessToken: accessToken,
    );
    return RadioStationsHubPayload.fromMap(_unwrapData(raw));
  }

  /// Backward-compatible convenience method returning the station list.
  Future<List<RadioStationModel>> getStations({
    String category = 'all',
    String? accessToken,
  }) async {
    final payload = await fetchStationsHub(
      category: category,
      accessToken: accessToken,
    );
    return payload.stations;
  }

  Future<RadioStationPlaybackPayload> fetchStationTracks(
    String stationId, {
    String? accessToken,
  }) async {
    final raw = await _service.fetchStationDetails(
      stationId,
      accessToken: accessToken,
    );
    return RadioStationPlaybackPayload.fromMap(_unwrapData(raw));
  }

  Future<RadioStationPlaybackPayload> createCustomStation({
    required String prompt,
    String? name,
    int noveltyRatio = 68,
    int minBpm = 90,
    int maxBpm = 130,
    required String accessToken,
  }) async {
    final raw = await _service.createCustomStation(
      prompt: prompt,
      name: name,
      noveltyRatio: noveltyRatio,
      minBpm: minBpm,
      maxBpm: maxBpm,
      accessToken: accessToken,
    );
    return RadioStationPlaybackPayload.fromMap(_unwrapData(raw));
  }

  Future<void> deleteCustomStation({
    required String stationId,
    required String accessToken,
  }) async {
    await _service.deleteCustomStation(
      stationId: stationId,
      accessToken: accessToken,
    );
  }

  Map<String, dynamic> _unwrapData(Map<String, dynamic> envelope) {
    final data = envelope['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return envelope;
  }
}
