import '../../../shared/exceptions/api_exception.dart';
import '../dto/register_dto.dart';
import '../dto/verify_email_dto.dart';
import '../models/auth_tokens_model.dart';
import '../models/session_user_model.dart';
import '../repositories/auth_user_repository.dart';
import 'jwt_token_service.dart';
import 'password_hash_service.dart';
import 'verification_email_sender.dart';

/// Orchestrates new account registration, Argon2id password hashing, duplicate
/// email prevention, email verification token persistence, and initial JWT
/// session issuance.
class AuthRegistrationService {
  const AuthRegistrationService({
    required this.authRepository,
    required this.passwordHashService,
    required this.jwtTokenService,
    this.verificationEmailSender,
  });

  final AuthRepositoryContract authRepository;
  final PasswordHashService passwordHashService;
  final JwtTokenService jwtTokenService;
  final VerificationEmailSender? verificationEmailSender;

  static const Duration emailVerificationTtl = Duration(hours: 24);

  Future<AuthTokensModel> register(RegisterDto dto) async {
    // Fail fast before writing to MongoDB if JWT signing is unconfigured.
    jwtTokenService.ensureSigningConfigured();

    final existing = await authRepository.findCredentialsByEmail(dto.email);
    if (existing != null) {
      throw const ConflictException(
        'An account already exists for this email.',
        code: 'email_already_in_use',
      );
    }

    final passwordHash = await passwordHashService.hashPassword(dto.password);
    final userId = 'usr_${jwtTokenService.generateOpaqueToken(byteLength: 16)}';
    final now = DateTime.now().toUtc();

    final createdUser = await authRepository.createUser(
      userId: userId,
      normalizedEmail: dto.email,
      passwordHash: passwordHash,
      displayName: dto.displayName,
      favoriteGenres: dto.favoriteGenres,
      acceptedTermsAt: now,
    );

    // Issue a hashed email verification token in MongoDB `email_verifications`.
    final verificationId =
        'ev_${jwtTokenService.generateOpaqueToken(byteLength: 16)}';
    final rawVerificationToken = jwtTokenService.generateOpaqueToken(
      byteLength: 32,
    );
    final verificationTokenHash = await jwtTokenService.hashOpaqueToken(
      rawVerificationToken,
    );
    final verificationExpiresAt = now.add(emailVerificationTtl);

    await authRepository.createEmailVerification(
      verificationId: verificationId,
      userId: createdUser.userId,
      normalizedEmail: createdUser.email,
      tokenHash: verificationTokenHash,
      expiresAt: verificationExpiresAt,
    );

    final emailDispatched =
        await verificationEmailSender?.sendVerificationEmail(
          toEmail: createdUser.email,
          displayName: createdUser.displayName,
          verificationToken: rawVerificationToken,
          expiresAt: verificationExpiresAt,
        ) ??
        false;

    // Issue an authenticated JWT session so the new listener can proceed
    // directly into onboarding and profile tuning.
    final sessionId =
        'ses_${jwtTokenService.generateOpaqueToken(byteLength: 18)}';
    final refreshToken = jwtTokenService.generateOpaqueToken(byteLength: 32);
    final refreshTokenHash = await jwtTokenService.hashOpaqueToken(
      refreshToken,
    );
    final sessionExpiresAt = now.add(jwtTokenService.refreshTokenDuration);

    await authRepository.createSession(
      sessionId: sessionId,
      userId: createdUser.userId,
      expiresAt: sessionExpiresAt,
      refreshTokenHash: refreshTokenHash,
    );

    final accessDuration = jwtTokenService.accessTokenDuration;
    final accessToken = jwtTokenService.issueAccessToken(
      userId: createdUser.userId,
      sessionId: sessionId,
      role: createdUser.role,
      expiresIn: accessDuration,
    );

    final sessionUser = SessionUserModel(
      userId: createdUser.userId,
      sessionId: sessionId,
      email: createdUser.email,
      displayName: createdUser.displayName,
      role: createdUser.role,
      accountStatus: createdUser.accountStatus,
      avatarUrl: createdUser.avatarUrl,
      isEmailVerified: createdUser.isEmailVerified,
      onboardingCompleted: createdUser.onboardingCompleted,
      expiresAt: sessionExpiresAt,
    );

    return AuthTokensModel(
      sessionUser: sessionUser,
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresInSeconds: accessDuration.inSeconds,
      emailVerificationStatus: 'pending',
      verificationEmailDispatched: emailDispatched,
    );
  }

  /// Verifies an email verification token and activates `users.isEmailVerified`.
  Future<void> verifyEmail(VerifyEmailDto dto) async {
    final tokenHash = await jwtTokenService.hashOpaqueToken(dto.token);
    final record = await authRepository.findEmailVerificationByTokenHash(
      tokenHash,
    );
    if (record == null) {
      throw const BadRequestException(
        'The verification link is invalid.',
        code: 'invalid_verification_token',
      );
    }
    if (record.used) {
      throw const BadRequestException(
        'This verification link has already been used.',
        code: 'verification_token_used',
      );
    }
    if (record.isExpiredAt(DateTime.now().toUtc())) {
      throw const BadRequestException(
        'This verification link has expired.',
        code: 'verification_token_expired',
      );
    }

    await authRepository.markEmailVerified(
      verificationId: record.verificationId,
      userId: record.userId,
    );
  }
}
