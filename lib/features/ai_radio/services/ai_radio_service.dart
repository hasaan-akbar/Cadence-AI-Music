import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// Fetches AI radio stations and live track streams.
class AiRadioService {
  AiRadioService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<Map<String, dynamic>> fetchStations() {
    return _apiClient.get(ApiEndpoints.radioStream);
  }
}
