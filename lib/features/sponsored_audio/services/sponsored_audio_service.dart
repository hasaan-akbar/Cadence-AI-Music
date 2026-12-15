import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';

/// REST client service for `/api/v1/sponsored-audio/*` (SRS Screen 44).
class SponsoredAudioService {
  SponsoredAudioService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Map<String, String>? _optionalHeaders(String? accessToken) {
    if (accessToken == null || accessToken.trim().isEmpty) return null;
    return <String, String>{'Authorization': 'Bearer ${accessToken.trim()}'};
  }

  Map<String, String> _requiredHeaders(String accessToken) => <String, String>{
    'Authorization': 'Bearer ${accessToken.trim()}',
  };

  Future<Map<String, dynamic>> fetchStatus({String? accessToken}) async {
    final response = await _apiClient.get(
      ApiEndpoints.sponsoredAudioStatus,
      headers: _optionalHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> updateConsent({
    required String accessToken,
    required bool consentAccepted,
  }) async {
    final response = await _apiClient.patch(
      ApiEndpoints.sponsoredAudioConsent,
      headers: _requiredHeaders(accessToken),
      body: <String, dynamic>{'consentAccepted': consentAccepted},
    );
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> saveOffer({
    required String accessToken,
    required String campaignId,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.sponsoredAudioSaveOffer(campaignId),
      headers: _requiredHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  Future<Map<String, dynamic>> removeOffer({
    required String accessToken,
    required String campaignId,
  }) async {
    final response = await _apiClient.delete(
      ApiEndpoints.sponsoredAudioRemoveOffer(campaignId),
      headers: _requiredHeaders(accessToken),
    );
    return _unwrapData(response);
  }

  static Map<String, dynamic> _unwrapData(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    return response;
  }
}
