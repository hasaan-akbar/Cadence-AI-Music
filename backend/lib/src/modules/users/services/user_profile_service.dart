import '../../../shared/exceptions/api_exception.dart';
import '../../media/models/media_upload_dto.dart';
import '../../media/repositories/media_repository.dart';
import '../dto/update_profile_dto.dart';
import '../models/user_profile_model.dart';
import '../repositories/user_profile_repository.dart';

/// Business logic for authenticated user profile reads and updates
/// (SRS FR-AUTH-05, §11.2), including GridFS avatar ownership validation.
class UserProfileService {
  const UserProfileService(this._repository, {this.mediaRepository});

  final UserProfileRepository _repository;
  final MediaRepository? mediaRepository;

  static final RegExp _mediaStreamPattern = RegExp(
    r'^/api/v1/media/([a-zA-Z0-9_-]{3,80})/stream$',
  );

  Future<UserProfileModel> getProfile(String userId) async {
    final profile = await _repository.findProfileByUserId(userId);
    if (profile == null) {
      throw const NotFoundException(
        'Authenticated user profile was not found.',
      );
    }
    return profile;
  }

  Future<UserProfileModel> updateProfile({
    required String userId,
    required UpdateProfileDto update,
  }) async {
    var effectiveUpdate = update;

    final referencedMediaId = _resolveReferencedMediaId(update);
    if (referencedMediaId != null) {
      final mediaRepo = mediaRepository;
      if (mediaRepo != null) {
        final media = await mediaRepo.findMediaById(referencedMediaId);
        if (media == null) {
          throw const NotFoundException(
            'Uploaded profile avatar media was not found.',
          );
        }
        if (media.ownerId != userId) {
          throw const ForbiddenException(
            'You can only attach profile avatar media uploaded by your account.',
          );
        }
        if (!MediaUploadDto.allowedImageMimeTypes.contains(
          media.mimeType.toLowerCase(),
        )) {
          throw const BadRequestException(
            'Profile avatar media must be an image (PNG, JPEG, or WebP).',
          );
        }
        effectiveUpdate = update.copyWithResolvedAvatar(
          avatarUrl: media.streamUrl,
          avatarMediaId: media.mediaId,
        );
      } else {
        effectiveUpdate = update.copyWithResolvedAvatar(
          avatarUrl:
              update.avatarUrl ?? '/api/v1/media/$referencedMediaId/stream',
          avatarMediaId: referencedMediaId,
        );
      }
    } else if (update.hasAvatarUrl && update.avatarUrl == null) {
      // Explicitly clearing avatar also clears any prior GridFS reference.
      effectiveUpdate = update.copyWithResolvedAvatar(
        avatarUrl: null,
        avatarMediaId: null,
      );
    }

    final updated = await _repository.updateProfile(
      userId: userId,
      update: effectiveUpdate,
    );
    if (updated == null) {
      throw const NotFoundException(
        'Authenticated user profile was not found.',
      );
    }
    return updated;
  }

  static String? _resolveReferencedMediaId(UpdateProfileDto update) {
    if (update.avatarMediaId != null && update.avatarMediaId!.isNotEmpty) {
      return update.avatarMediaId;
    }
    final url = update.avatarUrl;
    if (url != null && url.isNotEmpty) {
      final match = _mediaStreamPattern.firstMatch(url);
      if (match != null) {
        return match.group(1);
      }
    }
    return null;
  }
}
