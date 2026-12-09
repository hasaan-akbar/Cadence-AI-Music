import '../../../shared/exceptions/api_exception.dart';

/// Validated request payload for `POST /api/v1/auth/reset-password`.
class ResetPasswordDto {
  const ResetPasswordDto({required this.token, required this.newPassword});

  static const int minPasswordLength = 8;
  static const int maxPasswordLength = 128;

  final String token;
  final String newPassword;

  factory ResetPasswordDto.fromJson(Map<String, Object?> json) {
    final rawToken = json['token'];
    if (rawToken is! String || rawToken.trim().isEmpty) {
      throw const BadRequestException(
        'Password reset token is required.',
        code: 'invalid_reset_token',
      );
    }

    final rawPassword = json['newPassword'];
    if (rawPassword is! String || rawPassword.isEmpty) {
      throw const BadRequestException(
        'New password is required.',
        code: 'invalid_password',
      );
    }
    if (rawPassword.length < minPasswordLength) {
      throw const BadRequestException(
        'Password must be at least 8 characters.',
        code: 'weak_password',
      );
    }
    if (rawPassword.length > maxPasswordLength) {
      throw const BadRequestException(
        'Password must be at most 128 characters.',
        code: 'invalid_password',
      );
    }

    return ResetPasswordDto(token: rawToken.trim(), newPassword: rawPassword);
  }
}
