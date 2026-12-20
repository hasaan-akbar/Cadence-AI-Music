import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart' show Sha256;
import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';

import '../../../config/security_config.dart';
import '../../../shared/exceptions/api_exception.dart';

/// Verified JWT access-token claims extracted by [JwtTokenService].
class VerifiedTokenClaims {
  const VerifiedTokenClaims({
    required this.userId,
    required this.sessionId,
    required this.role,
    this.expiresAt,
  });

  final String userId;
  final String sessionId;
  final String role;
  final DateTime? expiresAt;

  Map<String, Object?> toContextMap() => <String, Object?>{
    'sub': userId,
    'sid': sessionId,
    'role': role,
    if (expiresAt != null) 'exp': expiresAt!.millisecondsSinceEpoch ~/ 1000,
  };
}

/// Issues and verifies RFC 7519 JWT bearer tokens and opaque refresh tokens.
class JwtTokenService {
  JwtTokenService(this._securityConfig, {Random? random})
    : _random = random ?? Random.secure();

  final SecurityConfig _securityConfig;
  final Random _random;

  Duration get accessTokenDuration => parseDuration(
    _securityConfig.accessTokenExpiry,
    const Duration(minutes: 15),
  );

  Duration get refreshTokenDuration => parseDuration(
    _securityConfig.refreshTokenExpiry,
    const Duration(days: 30),
  );

  /// Throws [ApiException] (503) if JWT signing is not configured.
  void ensureSigningConfigured() {
    if (!_securityConfig.hasJwtSecret) {
      throw const ApiException(
        statusCode: 503,
        code: 'auth_unavailable',
        message: 'Authentication token signing is not configured.',
      );
    }
  }

  /// Signs a new HMAC-SHA256 JWT access token for the authenticated session.
  String issueAccessToken({
    required String userId,
    required String sessionId,
    required String role,
    Duration? expiresIn,
  }) {
    ensureSigningConfigured();

    final jwt = JWT(<String, Object?>{
      'sub': userId,
      'sid': sessionId,
      'role': role,
    });
    return jwt.sign(
      SecretKey(_securityConfig.jwtSecret),
      expiresIn: expiresIn ?? accessTokenDuration,
    );
  }

  /// Generates a cryptographically random opaque token (for refresh tokens or
  /// session IDs).
  String generateOpaqueToken({int byteLength = 32}) {
    final bytes = List<int>.generate(
      byteLength,
      (_) => _random.nextInt(256),
      growable: false,
    );
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Computes a SHA-256 hex digest so raw refresh tokens are never persisted.
  Future<String> hashOpaqueToken(String rawToken) async {
    final hash = await Sha256().hash(utf8.encode(rawToken));
    final buffer = StringBuffer();
    for (final byte in hash.bytes) {
      buffer.write(byte.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  VerifiedTokenClaims verifyAccessToken(String token) {
    if (!_securityConfig.hasJwtSecret) {
      throw const ApiException(
        statusCode: 503,
        code: 'auth_unavailable',
        message: 'Authentication token verification is not configured.',
      );
    }

    try {
      final jwt = JWT.verify(token, SecretKey(_securityConfig.jwtSecret));
      final payload = jwt.payload;
      if (payload is! Map) {
        throw const UnauthorizedException('Invalid authentication token.');
      }

      final userId = payload['sub'];
      final sessionId = payload['sid'];
      final role = payload['role'];
      if (userId is! String ||
          userId.isEmpty ||
          sessionId is! String ||
          sessionId.isEmpty) {
        throw const UnauthorizedException(
          'Authentication token is missing claims.',
        );
      }

      final rawExp = payload['exp'];
      final expiresAt = rawExp is int
          ? DateTime.fromMillisecondsSinceEpoch(rawExp * 1000, isUtc: true)
          : null;

      return VerifiedTokenClaims(
        userId: userId,
        sessionId: sessionId,
        role: role is String && role.isNotEmpty ? role : 'listener',
        expiresAt: expiresAt,
      );
    } on JWTExpiredException {
      throw const UnauthorizedException('Session token has expired.');
    } on JWTException {
      throw const UnauthorizedException('Invalid authentication token.');
    }
  }

  /// Parses compact duration strings like `15m`, `24h`, `30d`, `3600s`.
  static Duration parseDuration(String raw, Duration fallback) {
    final trimmed = raw.trim().toLowerCase();
    final match = RegExp(r'^(\d+)([smhd])$').firstMatch(trimmed);
    if (match == null) return fallback;
    final amount = int.tryParse(match.group(1)!);
    if (amount == null || amount <= 0) return fallback;
    return switch (match.group(2)) {
      's' => Duration(seconds: amount),
      'm' => Duration(minutes: amount),
      'h' => Duration(hours: amount),
      'd' => Duration(days: amount),
      _ => fallback,
    };
  }
}
