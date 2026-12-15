import 'dart:convert';
import 'dart:typed_data';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/network_exceptions.dart';

/// REST API client for reading and updating the authenticated user's profile
/// (`GET` / `PATCH /api/v1/users/me`) and uploading profile avatar images to
/// MongoDB GridFS (`POST /api/v1/media/upload`).
class ProfileService {
  ProfileService({ApiClient? apiClient})
    : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  /// Fetches the authenticated user's profile and real MongoDB statistics.
  Future<Map<String, dynamic>> fetchCurrentProfile({
    required String accessToken,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.currentUser,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  /// Updates permitted editable profile fields (`displayName`, `bio`,
  /// `avatarUrl`, `avatarMediaId`, `handle`, `favoriteGenres`) for the
  /// authenticated user.
  Future<Map<String, dynamic>> updateCurrentProfile({
    required String accessToken,
    required Map<String, dynamic> updates,
  }) async {
    final response = await _apiClient.patch(
      ApiEndpoints.currentUser,
      body: updates,
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  /// Uploads a validated profile avatar image to MongoDB GridFS via
  /// `POST /api/v1/media/upload` with `purpose: 'profile_avatar'`.
  Future<Map<String, dynamic>> uploadAvatarMedia({
    required String accessToken,
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    final response = await _apiClient.post(
      ApiEndpoints.mediaUpload,
      body: <String, dynamic>{
        'fileName': fileName,
        'mimeType': mimeType,
        'purpose': 'profile_avatar',
        'dataBase64': base64Encode(bytes),
      },
      headers: ApiClient.bearerHeaders(accessToken),
    );
    return _extractData(response);
  }

  static Map<String, dynamic> _extractData(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    if (response.containsKey('userId') || response.containsKey('mediaId')) {
      return response;
    }
    throw const NetworkException(
      'Malformed profile response returned by server.',
    );
  }
}
