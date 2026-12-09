import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../models/onboarding_state.dart';

/// REST service persisting onboarding preferences via the Dart Shelf backend.
class OnboardingService {
  OnboardingService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Sends `PATCH /api/v1/users/me/preferences` with Bearer authentication.
  Future<Map<String, dynamic>> saveUserPreferences({
    required String accessToken,
    required OnboardingPreferences preferences,
  }) {
    return _apiClient.patch(
      ApiEndpoints.userPreferences,
      body: preferences.toPayload(),
      headers: ApiClient.bearerHeaders(accessToken),
    );
  }
}
