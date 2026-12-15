import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/network_exceptions.dart';

/// REST API client for authenticated security operations
/// (`/api/v1/users/me/security/*`, SRS FR-AUTH-06, FR-SEC-01, FR-SEC-02).
class SecurityService {
  SecurityService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<Map<String, dynamic>> fetchSecurityOverview({
    required String accessToken,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.userSecurity,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  Future<Map<String, dynamic>> changePassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.userChangePassword,
      body: <String, dynamic>{
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  Future<Map<String, dynamic>> revokeSession({
    required String accessToken,
    required String sessionId,
  }) async {
    final response = await _apiClient.delete(
      ApiEndpoints.userSecuritySession(sessionId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  Future<Map<String, dynamic>> revokeOtherSessions({
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.userRevokeOtherSessions,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  Future<Map<String, dynamic>> exportAccountData({
    required String accessToken,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.userSecurityExport,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  Future<Map<String, dynamic>> deleteAccount({
    required String accessToken,
    required String currentPassword,
    required String confirmation,
  }) async {
    final response = await _apiClient.delete(
      ApiEndpoints.userDeleteAccount,
      body: <String, dynamic>{
        'currentPassword': currentPassword,
        'confirmation': confirmation,
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  static Map<String, dynamic> _extractData(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (response.containsKey('userId') ||
        response.containsKey('exportedAt') ||
        response.containsKey('revokedCount') ||
        response.containsKey('passwordUpdated') ||
        response.containsKey('deleted')) {
      return response;
    }
    throw const NetworkException(
      'Malformed security response returned by server.',
    );
  }
}
