import '../../../shared/exceptions/api_exception.dart';
import '../models/session_user_model.dart';
import '../repositories/session_repository.dart';
import 'jwt_token_service.dart';

/// Validates JWT bearer tokens and verifies active backend-managed sessions
/// against MongoDB without performing database queries for invalid tokens.
class AuthSessionService {
  const AuthSessionService({
    required this.tokenService,
    required this.sessionRepository,
    this.verifyActiveSession = false,
  });

  final JwtTokenService tokenService;
  final SessionRepository sessionRepository;

  /// When `true` (always enabled in production `bin/server.dart`), verifies
  /// every bearer token against the persisted session record so logged-out or
  /// revoked sessions are rejected immediately rather than waiting for JWT exp.
  final bool verifyActiveSession;

  /// Verifies [bearerToken] cryptographically, and when [verifyActiveSession]
  /// is enabled also verifies the persisted session has not been revoked or
  /// expired.
  Future<Map<String, Object?>> verifyBearerToken(String bearerToken) async {
    final claims = tokenService.verifyAccessToken(bearerToken).toContextMap();
    if (!verifyActiveSession) {
      return claims;
    }
    final sessionId = claims['sid'];
    if (sessionId is! String || sessionId.isEmpty) {
      throw const UnauthorizedException('Invalid session context.');
    }
    final session = await sessionRepository.findSessionById(sessionId);
    final now = DateTime.now().toUtc();
    if (session == null ||
        session.userId != claims['sub'] ||
        session.revoked ||
        session.isExpiredAt(now)) {
      throw const UnauthorizedException('Session has expired or been revoked.');
    }
    return claims;
  }

  /// Validates the session and user account referenced by verified JWT [claims].
  Future<SessionUserModel> resolveActiveSession(
    Map<String, Object?> claims, {
    DateTime? now,
  }) async {
    final userId = claims['sub'];
    final sessionId = claims['sid'];
    if (userId is! String ||
        userId.isEmpty ||
        sessionId is! String ||
        sessionId.isEmpty) {
      throw const UnauthorizedException('Invalid session context.');
    }

    final session = await sessionRepository.findSessionById(sessionId);
    final currentTime = (now ?? DateTime.now()).toUtc();
    if (session == null ||
        session.userId != userId ||
        session.revoked ||
        session.isExpiredAt(currentTime)) {
      throw const UnauthorizedException('Session has expired or been revoked.');
    }

    final user = await sessionRepository.findUserById(userId);
    if (user == null) {
      throw const UnauthorizedException('Account no longer exists.');
    }
    if (!user.isActive) {
      throw const ForbiddenException('This account is currently disabled.');
    }

    return SessionUserModel(
      userId: user.userId,
      sessionId: session.sessionId,
      email: user.email,
      displayName: user.displayName,
      role: user.role,
      accountStatus: user.accountStatus,
      avatarUrl: user.avatarUrl,
      isEmailVerified: user.isEmailVerified,
      onboardingCompleted: user.onboardingCompleted,
      expiresAt: session.expiresAt,
    );
  }
}
