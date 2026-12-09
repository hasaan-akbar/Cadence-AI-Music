import '../../../shared/exceptions/api_exception.dart';
import '../dto/login_dto.dart';
import '../models/auth_tokens_model.dart';
import '../models/session_user_model.dart';
import '../repositories/auth_user_repository.dart';
import 'jwt_token_service.dart';
import 'password_hash_service.dart';

/// Orchestrates email/password authentication, Argon2id password verification,
/// MongoDB session creation, JWT issuance, and session revocation on logout.
class AuthLoginService {
  const AuthLoginService({
    required this.authRepository,
    required this.passwordHashService,
    required this.jwtTokenService,
  });

  final AuthRepositoryContract authRepository;
  final PasswordHashService passwordHashService;
  final JwtTokenService jwtTokenService;

  static const ApiException _invalidCredentialsException = ApiException(
    statusCode: 401,
    code: 'invalid_credentials',
    message: 'Incorrect email or password.',
  );

  Future<AuthTokensModel> login(LoginDto dto) async {
    final user = await authRepository.findCredentialsByEmail(dto.email);
    if (user == null) {
      throw _invalidCredentialsException;
    }

    final verified = await passwordHashService.verifyPassword(
      password: dto.password,
      encodedHash: user.passwordHash,
    );
    if (!verified) {
      throw _invalidCredentialsException;
    }

    if (!user.isActive) {
      throw const ForbiddenException('This account has been disabled.');
    }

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
}
