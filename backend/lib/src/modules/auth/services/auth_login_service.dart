import '../../../shared/exceptions/api_exception.dart';
import '../dto/login_dto.dart';
import '../models/auth_tokens_model.dart';
import '../models/session_user_model.dart';
import '../repositories/auth_user_repository.dart';
import 'jwt_token_service.dart';
import 'login_attempt_tracker.dart';
import 'password_hash_service.dart';

/// Orchestrates email/password authentication, Argon2id password verification,
/// MongoDB session creation, JWT issuance, and session revocation on logout.
class AuthLoginService {
  AuthLoginService({
    required this.authRepository,
    required this.passwordHashService,
    required this.jwtTokenService,
    LoginAttemptTracker? attemptTracker,
  }) : attemptTracker = attemptTracker ?? LoginAttemptTracker();

  final AuthRepositoryContract authRepository;
  final PasswordHashService passwordHashService;
  final JwtTokenService jwtTokenService;
  final LoginAttemptTracker attemptTracker;

  /// Lazily computed Argon2id hash verified when the email is unknown so the
  /// response time of unknown-account and wrong-password logins is equivalent
  /// (prevents user enumeration through timing).
  Future<String>? _decoyHash;

  static const ApiException _invalidCredentialsException = ApiException(
    statusCode: 401,
    code: 'invalid_credentials',
    message: 'Incorrect email or password.',
  );

  Future<AuthTokensModel> login(LoginDto dto) async {
    attemptTracker.assertNotLocked(dto.email);

    final user = await authRepository.findCredentialsByEmail(dto.email);
    if (user == null) {
      final decoy = await (_decoyHash ??= passwordHashService.hashPassword(
        'cadence-decoy-password-not-a-real-credential',
      ));
      await passwordHashService.verifyPassword(
        password: dto.password,
        encodedHash: decoy,
      );
      attemptTracker.recordFailure(dto.email);
      throw _invalidCredentialsException;
    }

    final verified = await passwordHashService.verifyPassword(
      password: dto.password,
      encodedHash: user.passwordHash,
    );
    if (!verified) {
      attemptTracker.recordFailure(dto.email);
      throw _invalidCredentialsException;
    }

    if (!user.isActive) {
      throw const ForbiddenException('This account has been disabled.');
    }
    attemptTracker.recordSuccess(dto.email);

    final sessionId =
        'ses_${jwtTokenService.generateOpaqueToken(byteLength: 18)}';
    final refreshToken = jwtTokenService.generateOpaqueToken(byteLength: 32);
    final refreshTokenHash = await jwtTokenService.hashOpaqueToken(
      refreshToken,
    );

    final sessionTtl = dto.rememberMe
        ? jwtTokenService.refreshTokenDuration
        : const Duration(hours: 24);
    final sessionExpiresAt = DateTime.now().toUtc().add(sessionTtl);

    await authRepository.createSession(
      sessionId: sessionId,
      userId: user.userId,
      expiresAt: sessionExpiresAt,
      refreshTokenHash: refreshTokenHash,
    );

    final accessDuration = jwtTokenService.accessTokenDuration;
    final accessToken = jwtTokenService.issueAccessToken(
      userId: user.userId,
      sessionId: sessionId,
      role: user.role,
      expiresIn: accessDuration,
    );

    final sessionUser = SessionUserModel(
      userId: user.userId,
      sessionId: sessionId,
      email: user.email,
      displayName: user.displayName,
      role: user.role,
      accountStatus: user.accountStatus,
      avatarUrl: user.avatarUrl,
      isEmailVerified: user.isEmailVerified,
      onboardingCompleted: user.onboardingCompleted,
      expiresAt: sessionExpiresAt,
    );

    return AuthTokensModel(
      sessionUser: sessionUser,
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresInSeconds: accessDuration.inSeconds,
    );
  }

  Future<void> logout(String sessionId) {
    return authRepository.revokeSession(sessionId);
  }

  /// Validates an opaque refresh token against MongoDB `refresh_tokens` and
  /// `sessions`, rotates the refresh token, and issues a fresh access JWT.
  Future<AuthTokensModel> refreshSession(
    String rawRefreshToken, {
    DateTime? now,
  }) async {
    final trimmed = rawRefreshToken.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException('Refresh token is required.');
    }

    final tokenHash = await jwtTokenService.hashOpaqueToken(trimmed);
    final currentTime = (now ?? DateTime.now()).toUtc();
    final tokenRecord = await authRepository.findRefreshTokenByHash(tokenHash);
    if (tokenRecord == null ||
        tokenRecord.revoked ||
        tokenRecord.isExpiredAt(currentTime)) {
      throw const UnauthorizedException(
        'Refresh token is invalid or has expired.',
      );
    }

    final session = await authRepository.findSessionById(tokenRecord.sessionId);
    if (session == null ||
        session.userId != tokenRecord.userId ||
        session.revoked ||
        session.isExpiredAt(currentTime)) {
      throw const UnauthorizedException('Session has expired or been revoked.');
    }

    final user = await authRepository.findUserById(tokenRecord.userId);
    if (user == null) {
      throw const UnauthorizedException('Account no longer exists.');
    }
    if (!user.isActive) {
      throw const ForbiddenException('This account has been disabled.');
    }

    final newRefreshToken = jwtTokenService.generateOpaqueToken(byteLength: 32);
    final newRefreshHash = await jwtTokenService.hashOpaqueToken(
      newRefreshToken,
    );
    await authRepository.rotateRefreshToken(
      sessionId: session.sessionId,
      userId: user.userId,
      previousTokenHash: tokenHash,
      newTokenHash: newRefreshHash,
      expiresAt: session.expiresAt,
    );

    final accessDuration = jwtTokenService.accessTokenDuration;
    final accessToken = jwtTokenService.issueAccessToken(
      userId: user.userId,
      sessionId: session.sessionId,
      role: user.role,
      expiresIn: accessDuration,
    );

    final sessionUser = SessionUserModel(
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

    return AuthTokensModel(
      sessionUser: sessionUser,
      accessToken: accessToken,
      refreshToken: newRefreshToken,
      expiresInSeconds: accessDuration.inSeconds,
    );
  }
}
