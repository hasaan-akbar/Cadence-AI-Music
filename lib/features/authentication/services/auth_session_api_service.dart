import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../models/user_model.dart';

/// REST client for verifying backend-managed authentication sessions.
class AuthSessionApiService {
  AuthSessionApiService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Validates [accessToken] against `GET /api/v1/auth/session` and returns
  /// the authenticated [UserModel], or `null` if the payload contains no user.
  Future<UserModel?> fetchCurrentSession(String accessToken) async {
    final response = await _apiClient.get(
      ApiEndpoints.authSession,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    final data = response['data'];
    if (data is! Map<String, dynamic>) return null;
    final rawUser = data['user'];
    if (rawUser is! Map<String, dynamic>) return null;
    return UserModel.fromMap(rawUser);
  }
}
