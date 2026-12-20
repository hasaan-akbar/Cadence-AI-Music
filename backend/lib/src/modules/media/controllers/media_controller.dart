import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../security/file_signature.dart';
import '../../../shared/constants/api_constants.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../models/media_upload_dto.dart';
import '../services/media_service.dart';

/// HTTP controller for MongoDB GridFS media endpoints (`/api/v1/media`).
class MediaController {
  const MediaController({required this.service, this.sessionService});

  final MediaService service;
  final AuthSessionService? sessionService;

  /// `POST /api/v1/media/upload` (strictly authenticated).
  Future<Response> uploadMedia(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = MediaUploadDto.fromJson(body, config: service.config);
    final payload = await service.uploadMedia(ownerId: userId, dto: dto);
    return ApiResponse.created(payload);
  }

  /// `GET /api/v1/media/<mediaId>/stream` (streams GridFS binary bytes).
  ///
  /// Public artwork (`playlist_cover`, `profile_avatar`) may be fetched without
  /// credentials; private media purposes require an authenticated owner token.
  Future<Response> streamMedia(Request request, String mediaId) async {
    final payload = await service.getMediaStream(mediaId);
    final isPublicArtwork = MediaUploadDto.isPublicImagePurpose(
      payload.record.purpose,
    );
    if (!isPublicArtwork) {
      final callerId = await _authenticateOptionalStreamCaller(request);
      if (callerId == null) {
        throw const UnauthorizedException(
          'Authentication is required to access this media resource.',
        );
      }
      if (payload.record.ownerId != callerId) {
        throw const ForbiddenException(
          'You do not have permission to access this media resource.',
        );
      }
    }

    final safeFileName = FileSignature.sanitizeFileName(
      payload.record.fileName,
      fallback: 'media',
    );
    return Response.ok(
      payload.bytes,
      headers: <String, String>{
        'content-type': payload.record.mimeType,
        'content-length': payload.bytes.length.toString(),
        'content-disposition': 'inline; filename="$safeFileName"',
        'x-content-type-options': 'nosniff',
        'cache-control': isPublicArtwork
            ? 'public, max-age=3600'
            : 'private, no-store',
      },
    );
  }

  Future<String?> _authenticateOptionalStreamCaller(Request request) async {
    final existingClaims = request.context[authContextKey];
    if (existingClaims is Map<String, Object?>) {
      final sub = existingClaims['sub'];
      if (sub is String && sub.isNotEmpty) return sub;
    }
    final authHeader = request.headers[BackendApiConstants.authorizationHeader];
    if (authHeader == null ||
        !authHeader.startsWith(BackendApiConstants.bearerPrefix)) {
      return null;
    }
    final token = authHeader
        .substring(BackendApiConstants.bearerPrefix.length)
        .trim();
    if (token.isEmpty || sessionService == null) return null;
    final claims = await sessionService!.verifyBearerToken(token);
    final sub = claims['sub'];
    return sub is String && sub.isNotEmpty ? sub : null;
  }

  String _requireUserId(Request request) {
    final claims = request.context[authContextKey];
    if (claims is! Map<String, Object?>) {
      throw const UnauthorizedException('Authentication is required.');
    }
    final userId = claims['sub'];
    if (userId is! String || userId.isEmpty) {
      throw const UnauthorizedException('Authenticated user ID is missing.');
    }
    return userId;
  }

  Future<Map<String, dynamic>> _readJsonObject(Request request) async {
    final raw = await request.readAsString();
    if (raw.trim().isEmpty) {
      throw const BadRequestException('Request body is required.');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const BadRequestException('Request body must be valid JSON.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const BadRequestException('Request body must be a JSON object.');
    }
    return decoded;
  }
}
