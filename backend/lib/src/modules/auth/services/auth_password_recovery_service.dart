import '../../../shared/exceptions/api_exception.dart';
import '../dto/forgot_password_dto.dart';
import '../dto/reset_password_dto.dart';
import '../repositories/auth_user_repository.dart';
import 'jwt_token_service.dart';
import 'password_hash_service.dart';
import 'password_reset_email_sender.dart';

/// Orchestrates password recovery token generation, SHA-256 hashed persistence,
/// expiry checks, Argon2id password rotation, and active session revocation.
class AuthPasswordRecoveryService {
  const AuthPasswordRecoveryService({
    required this.authRepository,
    required this.passwordHashService,
    required this.jwtTokenService,
    this.emailSender,
  });

  final AuthRepositoryContract authRepository;
  final PasswordHashService passwordHashService;
  final JwtTokenService jwtTokenService;
  final PasswordResetEmailSender? emailSender;

  /// Reset links remain active for 15 minutes (matching Cadence security copy).
  static const Duration resetTokenTtl = Duration(minutes: 15);

  /// Generates and stores a time-limited SHA-256 hashed reset token for active
  /// accounts matching [dto.email], then dispatches the recovery email.
  ///
  /// Always completes silently without exposing whether the account exists or
  /// returning any token material (anti-enumeration guarantee).
  Future<void> requestPasswordReset(ForgotPasswordDto dto) async {
    final user = await authRepository.findCredentialsByEmail(dto.email);
    if (user == null || !user.isActive) {
      return;
    }

    final now = DateTime.now().toUtc();
    final expiresAt = now.add(resetTokenTtl);
    final resetId =
        'pwr_${jwtTokenService.generateOpaqueToken(byteLength: 16)}';
    final rawToken = jwtTokenService.generateOpaqueToken(byteLength: 32);
    final tokenHash = await jwtTokenService.hashOpaqueToken(rawToken);

    await authRepository.createPasswordReset(
      resetId: resetId,
      userId: user.userId,
      normalizedEmail: user.email,
      tokenHash: tokenHash,
      expiresAt: expiresAt,
    );

    await emailSender?.sendPasswordResetEmail(
      toEmail: user.email,
      displayName: user.displayName,
      resetToken: rawToken,
      expiresAt: expiresAt,
    );
  }

  /// Validates the supplied reset token, hashes the new password with Argon2id,
  /// marks the token used, and revokes all active sessions for the account.
  Future<void> resetPassword(ResetPasswordDto dto) async {
    final tokenHash = await jwtTokenService.hashOpaqueToken(dto.token);
    final record = await authRepository.findPasswordResetByTokenHash(tokenHash);
    if (record == null) {
      throw const BadRequestException(
        'The password reset link or token is invalid.',
        code: 'invalid_reset_token',
      );
    }
    if (record.used) {
      throw const BadRequestException(
        'This password reset token has already been used.',
        code: 'reset_token_used',
      );
    }
    if (record.isExpiredAt(DateTime.now().toUtc())) {
      throw const BadRequestException(
        'This password reset token has expired. Please request a new link.',
        code: 'reset_token_expired',
      );
    }

    final newPasswordHash = await passwordHashService.hashPassword(
      dto.newPassword,
    );
    await authRepository.completePasswordReset(
      resetId: record.resetId,
      userId: record.userId,
      newPasswordHash: newPasswordHash,
    );
  }
}
