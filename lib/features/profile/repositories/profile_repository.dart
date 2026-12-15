import 'dart:typed_data';

import '../models/profile_model.dart';
import '../services/profile_service.dart';

/// Metadata returned after storing a profile avatar image in MongoDB GridFS.
class UploadedAvatarMedia {
  const UploadedAvatarMedia({required this.mediaId, required this.url});

  final String mediaId;
  final String url;
}

/// Repository coordinating authenticated user profile reads, updates, and
/// GridFS avatar uploads against the Cadence AI Dart backend and MongoDB.
class ProfileRepository {
  ProfileRepository({ProfileService? service})
    : _service = service ?? ProfileService();

  final ProfileService _service;

  Future<ProfileModel> getCurrentProfile({required String accessToken}) async {
    final data = await _service.fetchCurrentProfile(accessToken: accessToken);
    return ProfileModel.fromMap(data);
  }

  Future<UploadedAvatarMedia> uploadAvatar({
    required String accessToken,
    required String fileName,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    final data = await _service.uploadAvatarMedia(
      accessToken: accessToken,
      fileName: fileName,
      mimeType: mimeType,
      bytes: bytes,
    );
    final mediaId = (data['mediaId'] as String?)?.trim() ?? '';
    final url = (data['url'] as String?)?.trim() ?? '';
    return UploadedAvatarMedia(
      mediaId: mediaId,
      url: url.isNotEmpty
          ? url
          : (mediaId.isNotEmpty ? '/api/v1/media/$mediaId/stream' : ''),
    );
  }

  Future<ProfileModel> updateCurrentProfile({
    required String accessToken,
    String? displayName,
    String? bio,
    bool includeBio = false,
    String? avatarUrl,
    bool includeAvatarUrl = false,
    String? avatarMediaId,
    bool includeAvatarMediaId = false,
    String? handle,
    List<String>? favoriteGenres,
  }) async {
    final payload = <String, dynamic>{};
    if (displayName != null) {
      payload['displayName'] = displayName;
    }
    if (includeBio) {
      payload['bio'] = bio;
    }
    if (includeAvatarUrl) {
      payload['avatarUrl'] = avatarUrl;
    }
    if (includeAvatarMediaId) {
      payload['avatarMediaId'] = avatarMediaId;
    }
    if (handle != null) {
      payload['handle'] = handle;
    }
    if (favoriteGenres != null) {
      payload['favoriteGenres'] = favoriteGenres;
    }
    final data = await _service.updateCurrentProfile(
      accessToken: accessToken,
      updates: payload,
    );
    return ProfileModel.fromMap(data);
  }
}
