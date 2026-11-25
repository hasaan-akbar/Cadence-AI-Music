import '../models/radio_station_model.dart';
import '../services/ai_radio_service.dart';

/// Repository providing AI radio station listings.
class RadioRepository {
  RadioRepository({AiRadioService? service})
    : _service = service ?? AiRadioService();

  final AiRadioService _service;

  Future<List<RadioStationModel>> getStations() async {
    final response = await _service.fetchStations();
    final items = response['stations'] as Iterable? ?? const <dynamic>[];
    return items
        .whereType<Map<String, dynamic>>()
        .map(RadioStationModel.fromMap)
        .toList();
  }
}
