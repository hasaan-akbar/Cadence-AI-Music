import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../../auth/services/auth_session_service.dart';
import '../dto/subscription_dto.dart';
import '../services/subscriptions_service.dart';

/// HTTP controller for `/api/v1/subscriptions/*` endpoints
/// (SRS FR-SUB-01, FR-SUB-02, Screen 33, BR-016).
class SubscriptionsController {
  const SubscriptionsController({
    required this.service,
    required this.sessionService,
  });

  final SubscriptionsService service;
  final AuthSessionService sessionService;

  /// `GET /api/v1/subscriptions/plans` (guest-safe; attaches caller entitlement
  /// when a valid Bearer JWT is supplied).
  Future<Response> listPlans(Request request) async {
    final userId = await _optionalUserId(request);
    final payload = await service.getPlansCatalog(userId: userId);
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/subscriptions/me` (strictly authenticated).
  Future<Response> getCurrentSubscription(Request request) async {
    final userId = _requireUserId(request);
    final payload = await service.getUserSubscription(userId);
    return ApiResponse.ok(payload);
  }

  /// `GET /api/v1/subscriptions/entitlements/check?feature=<key>`
  /// (strictly authenticated backend entitlement verification).
  Future<Response> checkEntitlement(Request request) async {
    final userId = _requireUserId(request);
    final query = EntitlementCheckQueryDto.fromQuery(
      request.url.queryParameters,
    );
    final result = await service.checkEntitlement(
      userId: userId,
      feature: query.feature,
    );
    return ApiResponse.ok(result.toApiJson());
  }

  /// `POST /api/v1/subscriptions/trial` (starts one-time 14-day Pro trial).
  Future<Response> startTrial(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readOptionalJsonObject(request);
    final dto = StartTrialDto.fromJson(body);
    final payload = await service.startTrial(userId: userId, dto: dto);
    return ApiResponse.created(payload);
  }

  /// `POST /api/v1/subscriptions/cancel` (confirmed cancellation).
  Future<Response> cancelSubscription(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readRequiredJsonObject(request);
    final dto = CancelSubscriptionDto.fromJson(body);
    final payload = await service.cancelSubscription(userId: userId, dto: dto);
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/subscriptions/checkout` (paid checkout intent).
  Future<Response> createCheckoutIntent(Request request) async {
    final userId = _requireUserId(request);
    final body = await _readRequiredJsonObject(request);
    final dto = CheckoutIntentDto.fromJson(body);
    final result = await service.createCheckoutIntent(userId: userId, dto: dto);
    final payload = <String, Object?>{
      ...result.transaction.toApiJson(),
      'replayed': result.replayed,
    };
    return result.replayed
        ? ApiResponse.ok(payload)
        : ApiResponse.created(payload);
  }

  /// `GET /api/v1/subscriptions/transactions` (strictly owner-scoped).
  Future<Response> listTransactions(Request request) async {
    final userId = _requireUserId(request);
    final rawLimit = request.url.queryParameters['limit'];
    final limit = int.tryParse(rawLimit ?? '') ?? 20;
    final payload = await service.listTransactions(
      userId: userId,
      limit: limit,
    );
    return ApiResponse.ok(payload);
  }

  /// `POST /api/v1/subscriptions/webhook` (HMAC-SHA256 verified payment
  /// provider callback; never accepts client JWTs as payment proof).
  Future<Response> handlePaymentWebhook(Request request) async {
    final rawBody = await request.readAsString();
    final signature = request.headers['x-cadence-signature'];
    final payload = await service.processSignedWebhook(
      rawBody: rawBody,
      signatureHeader: signature,
    );
    return ApiResponse.ok(payload);
  }

  Future<String?> _optionalUserId(Request request) async {
    final authHeader = request.headers['authorization'];
    if (authHeader == null || !authHeader.startsWith('Bearer ')) {
      return null;
    }
    final token = authHeader.substring('Bearer '.length).trim();
    if (token.isEmpty) return null;
    final claims = await sessionService.verifyBearerToken(token);
    final sub = claims['sub'];
    return sub is String && sub.isNotEmpty ? sub : null;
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

  static Future<Map<String, Object?>> _readOptionalJsonObject(
    Request request,
  ) async {
    final raw = await request.readAsString();
    if (raw.trim().isEmpty) return const <String, Object?>{};
    return _decodeObject(raw);
  }

  static Future<Map<String, Object?>> _readRequiredJsonObject(
    Request request,
  ) async {
    final raw = await request.readAsString();
    if (raw.trim().isEmpty) {
      throw const BadRequestException('Request body must not be empty.');
    }
    return _decodeObject(raw);
  }

  static Map<String, Object?> _decodeObject(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const BadRequestException('Request body must be valid JSON.');
    }
    if (decoded is! Map<String, Object?>) {
      throw const BadRequestException('Request body must be a JSON object.');
    }
    return decoded;
  }
}
