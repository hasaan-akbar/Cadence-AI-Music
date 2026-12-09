import '../../../shared/exceptions/api_exception.dart';

/// Validated request payload for `POST /api/v1/auth/verify-email`.
class VerifyEmailDto {
  const VerifyEmailDto({required this.token});

  final String token;

  factory VerifyEmailDto.fromJson(Map<String, Object?> json) {
    final rawToken = json['token'];
    if (rawToken is! String || rawToken.trim().isEmpty) {
      throw const BadRequestException(
        'Verification token is required.',
        code: 'invalid_verification_token',
      );
    }
    return VerifyEmailDto(token: rawToken.trim());
  }
}
