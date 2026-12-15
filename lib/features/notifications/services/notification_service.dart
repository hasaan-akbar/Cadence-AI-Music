import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/network_exceptions.dart';

/// REST API client for the authenticated user's notification inbox and
/// notification preferences (`/api/v1/notifications/*`, SRS FR-NOT-01, Screen 26).
class NotificationService {
  NotificationService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  Future<Map<String, dynamic>> fetchNotifications({
    required String accessToken,
    int page = 1,
    int limit = 20,
    bool unreadOnly = false,
    String? type,
  }) async {
    final query = <String, String>{
      'page': page.toString(),
      'limit': limit.toString(),
      if (unreadOnly) 'unreadOnly': 'true',
      if (type != null && type.isNotEmpty && type != 'all') 'type': type,
    };
    final response = await _apiClient.get(
      ApiEndpoints.notifications,
      queryParameters: query,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  Future<Map<String, dynamic>> markAsRead({
    required String accessToken,
    required String notificationId,
  }) async {
    final response = await _apiClient.patch(
      ApiEndpoints.notificationMarkRead(notificationId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  Future<Map<String, dynamic>> markAllAsRead({
    required String accessToken,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.notificationsReadAll,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  Future<Map<String, dynamic>> deleteNotification({
    required String accessToken,
    required String notificationId,
  }) async {
    final response = await _apiClient.delete(
      ApiEndpoints.notificationItem(notificationId),
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  Future<Map<String, dynamic>> clearAll({required String accessToken}) async {
    final response = await _apiClient.delete(
      ApiEndpoints.notifications,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  Future<Map<String, dynamic>> updatePreferences({
    required String accessToken,
    required Map<String, dynamic> updates,
  }) async {
    final response = await _apiClient.patch(
      ApiEndpoints.notificationsPreferences,
      body: updates,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  static Map<String, dynamic> _extractData(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map<String, dynamic>) return data;
    if (data is Map) return Map<String, dynamic>.from(data);
    if (response.containsKey('notifications') ||
        response.containsKey('pushEnabled') ||
        response.containsKey('id')) {
      return response;
    }
    throw const NetworkException(
      'Malformed notifications response returned by server.',
    );
  }
}
