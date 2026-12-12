import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../models/media_upload_dto.dart';
import '../services/media_service.dart';

/// HTTP controller for MongoDB GridFS media endpoints (`/api/v1/media`).
class MediaController {
  const MediaController({required this.service});

  final MediaService service;

  /// `POST /api/v1/media/upload` (strictly authenticated).
  Future<Response> uploadMedia(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readJsonObject(request);
    final dto = MediaUploadDto.fromJson(body, config: service.config);
    final payload = await service.uploadMedia(ownerId: userId, dto: dto);
    return ApiResponse.created(payload);
  }

  /// `GET /api/v1/media/<mediaId>/stream` (streams GridFS binary bytes).
  Future<Response> streamMedia(Request request, String mediaId) async {
    final payload = await service.getMediaStream(mediaId);
    return Response.ok(
      payload.bytes,
      headers: <String, String>{
        'content-type': payload.record.mimeType,
        'content-length': payload.bytes.length.toString(),
        'cache-control': 'public, max-age=3600',
      },
    );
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
