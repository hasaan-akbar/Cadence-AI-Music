import 'dart:convert';

import 'package:shelf/shelf.dart';

import '../../../middleware/authentication_middleware.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../../../shared/responses/api_response.dart';
import '../dto/forgot_password_dto.dart';
import '../dto/login_dto.dart';
import '../dto/register_dto.dart';
import '../dto/reset_password_dto.dart';
import '../dto/verify_email_dto.dart';
import '../services/auth_login_service.dart';
import '../services/auth_password_recovery_service.dart';
import '../services/auth_registration_service.dart';

/// HTTP controller for registration, email verification, sign-in, password
/// recovery, and session logout endpoints.
class AuthController {
  const AuthController(
    this._loginService, {
    this.registrationService,
    this.passwordRecoveryService,
  });

  final AuthLoginService _loginService;
  final AuthRegistrationService? registrationService;
  final AuthPasswordRecoveryService? passwordRecoveryService;

  Future<Response> register(Request request) async {
    final service = registrationService;
    if (service == null) {
      throw const NotImplementedException(
        'Registration service is not configured.',
      );
    }
    final decoded = await _decodeJsonObject(request);
    final dto = RegisterDto.fromJson(decoded);
    final result = await service.register(dto);
    return ApiResponse.created(result.toJson());
  }

  Future<Response> verifyEmail(Request request) async {
    final service = registrationService;
    if (service == null) {
      throw const NotImplementedException(
        'Email verification service is not configured.',
      );
    }
    final decoded = await _decodeJsonObject(request);
    final dto = VerifyEmailDto.fromJson(decoded);
    await service.verifyEmail(dto);
    return ApiResponse.ok(<String, Object?>{'verified': true});
  }

  Future<Response> forgotPassword(Request request) async {
    final service = passwordRecoveryService;
    if (service == null) {
      throw const NotImplementedException(
        'Password recovery service is not configured.',
      );
    }
    final decoded = await _decodeJsonObject(request);
    final dto = ForgotPasswordDto.fromJson(decoded);
    await service.requestPasswordReset(dto);
    // Generic non-enumerating response: never reveal account existence or token.
    return ApiResponse.ok(<String, Object?>{
      'message':
          'If an account exists for that email, a reset link has been sent.',
      'expiresInMinutes': AuthPasswordRecoveryService.resetTokenTtl.inMinutes,
    });
  }

  Future<Response> resetPassword(Request request) async {
    final service = passwordRecoveryService;
    if (service == null) {
      throw const NotImplementedException(
        'Password recovery service is not configured.',
      );
    }
    final decoded = await _decodeJsonObject(request);
    final dto = ResetPasswordDto.fromJson(decoded);
    await service.resetPassword(dto);
    return ApiResponse.ok(<String, Object?>{
      'passwordUpdated': true,
      'message': 'Your password has been updated. Please sign in again.',
    });
  }

  Future<Response> login(Request request) async {
    final decoded = await _decodeJsonObject(request);
    final dto = LoginDto.fromJson(decoded);
    final result = await _loginService.login(dto);
    return ApiResponse.ok(result.toJson());
  }

  Future<Response> refresh(Request request) async {
    final decoded = await _decodeJsonObject(request);
    final rawToken = decoded['refreshToken'];
    if (rawToken is! String || rawToken.trim().isEmpty) {
      throw const BadRequestException('Field "refreshToken" is required.');
    }
    final result = await _loginService.refreshSession(rawToken);
    return ApiResponse.ok(result.toJson());
  }

  Future<Response> logout(Request request) async {
    final claims = request.context[authContextKey];
    if (claims is! Map<String, Object?>) {
      throw const UnauthorizedException('Authentication context is missing.');
    }
    final sessionId = claims['sid'];
    if (sessionId is! String || sessionId.isEmpty) {
      throw const UnauthorizedException('Session identifier is missing.');
    }

    await _loginService.logout(sessionId);
    return ApiResponse.ok(<String, Object?>{'revoked': true});
  }

  static Future<Map<String, Object?>> _decodeJsonObject(Request request) async {
    final bodyString = await request.readAsString();
    if (bodyString.trim().isEmpty) {
      throw const BadRequestException('Request body must not be empty.');
    }

    final Object? decoded;
    try {
      decoded = jsonDecode(bodyString);
    } on FormatException {
      throw const BadRequestException('Request body must be valid JSON.');
    }
    if (decoded is! Map<String, Object?>) {
      throw const BadRequestException('Request body must be a JSON object.');
    }
    return decoded;
  }
}
