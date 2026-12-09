import '../../../shared/exceptions/api_exception.dart';

/// Validated request payload for `POST /api/v1/auth/forgot-password`.
class ForgotPasswordDto {
  const ForgotPasswordDto({required this.email});

  static final RegExp _emailPattern = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  final String email;

  factory ForgotPasswordDto.fromJson(Map<String, Object?> json) {
    final rawEmail = json['email'];
    if (rawEmail is! String || rawEmail.trim().isEmpty) {
      throw const BadRequestException(
        'Email address is required.',
        code: 'invalid_email',
      );
    }
    final email = rawEmail.trim().toLowerCase();
    if (email.length > 254 || !_emailPattern.hasMatch(email)) {
      throw const BadRequestException(
        'Enter a valid email address.',
        code: 'invalid_email',
      );
    }
    return ForgotPasswordDto(email: email);
  }
}
