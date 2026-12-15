import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/download_dto.dart';
import '../services/downloads_service.dart';

/// HTTP controller for owner-scoped offline download metadata and eligibility
/// endpoints mounted at `/api/v1/downloads` (SRS FR-DL-01, FR-DL-02).
class DownloadsController {
  const DownloadsController(this._service);

  final DownloadsService _service;

  /// `GET /api/v1/downloads?category=&status=&sort=&q=&includeAvailable=`
  Future<Response> listDownloads(Request request) async {
    final userId = _requireUserId(request);
    final query = DownloadsQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final payload = await _service.listDownloads(userId: userId, query: query);
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/downloads`
  Future<Response> registerDownload(Request request) async {
    final userId = _requireUserId(request);
    final json = await _decodeJsonBody(request);
    final dto = RegisterDownloadDto.fromJson(json);
    final result = await _service.registerDownload(userId: userId, dto: dto);
    final data = result.record.toApiJson();
    return result.created ? ApiResponse.created(data) : ApiResponse.ok(data);
  }

  /// `PATCH /api/v1/downloads/<trackId>`
  Future<Response> updateDownload(Request request, String trackId) async {
    final userId = _requireUserId(request);
    final json = await _decodeJsonBody(request);
    final dto = UpdateDownloadStatusDto.fromJson(json);
    final updated = await _service.updateDownload(
      userId: userId,
      trackId: trackId,
      dto: dto,
    );
    return ApiResponse.ok(updated.toApiJson());
  }

  /// `DELETE /api/v1/downloads/<trackId>`
  Future<Response> removeDownload(Request request, String trackId) async {
    final userId = _requireUserId(request);
    final result = await _service.removeDownload(
      userId: userId,
      trackId: trackId,
    );
    return ApiResponse.ok(result);
  }

  /// `DELETE /api/v1/downloads`
  Future<Response> clearDownloads(Request request) async {
    final userId = _requireUserId(request);
    final result = await _service.clearDownloads(userId: userId);
    return ApiResponse.ok(result);
  }

  static Future<Map<String, dynamic>> _decodeJsonBody(Request request) async {
    final raw = await request.readAsString();
    if (raw.trim().isEmpty) {
      throw const BadRequestException('Request body must be valid JSON.');
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw const BadRequestException('Request body must be a JSON object.');
      }
      return decoded;
    } on FormatException {
      throw const BadRequestException('Malformed JSON request body.');
    }
  }

  static String _requireUserId(Request request) {
    final claims = request.context[authContextKey];
    if (claims is! Map<String, Object?>) {
      throw const UnauthorizedException('Authentication context is missing.');
    }
    final userId = claims['sub'];
    if (userId is! String || userId.isEmpty) {
      throw const UnauthorizedException('Authenticated user ID is missing.');
    }
    return userId;
  }
}
