import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/insights_query_dto.dart';
import '../services/insights_service.dart';

/// HTTP controller for strictly user-owned Listening Insights endpoints
/// mounted at `/api/v1/insights` (SRS Screen 22, FR-AN-01).
class InsightsController {
  const InsightsController(this._service);

  final InsightsService _service;

  /// `GET /api/v1/insights?period=week|month|all`
  Future<Response> getMyInsights(Request request) async {
    final userId = _requireUserId(request);
    final query = InsightsQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final snapshot = await _service.getInsightsForUser(
      userId: userId,
      period: query.period,
    );
    return ApiResponse.ok(snapshot.toApiJson());
  }

  /// `GET /api/v1/insights/export?period=week|month|all`
  Future<Response> exportMyInsights(Request request) async {
    final userId = _requireUserId(request);
    final query = InsightsQueryDto.fromQueryParameters(
      request.url.queryParameters,
    );
    final exportDoc = await _service.exportInsightsForUser(
      userId: userId,
      period: query.period,
    );
    return ApiResponse.ok(exportDoc);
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
