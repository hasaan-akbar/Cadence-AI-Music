import '../../../shared/exceptions/api_exception.dart';

/// Validated request payload for `POST /api/v1/auth/login`.
class LoginDto {
  const LoginDto({
    required this.email,
    required this.password,
    this.rememberMe = true,
  });

  static final RegExp _emailRegExp = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  final String email;
  final String password;
  final bool rememberMe;

  factory LoginDto.fromJson(Map<String, Object?> json) {
    final rawEmail = json['email'];
    if (rawEmail is! String || rawEmail.trim().isEmpty) {
      throw const BadRequestException(
        'Email is required.',
        code: 'invalid_email',
      );
    }
    final normalizedEmail = rawEmail.trim().toLowerCase();
    if (!_emailRegExp.hasMatch(normalizedEmail)) {
      throw const BadRequestException(
        'Enter a valid email address.',
        code: 'invalid_email',
      );
    }

    final rawPassword = json['password'];
    if (rawPassword is! String || rawPassword.isEmpty) {
      throw const BadRequestException(
        'Password is required.',
        code: 'invalid_password',
      );
    }

    final rawRemember = json['rememberMe'];
    if (rawRemember != null && rawRemember is! bool) {
      throw const BadRequestException(
        'rememberMe must be a boolean.',
        code: 'invalid_remember_me',
      );
    }

    return LoginDto(
      email: normalizedEmail,
      password: rawPassword,
      rememberMe: rawRemember as bool? ?? true,
    );
  }
}
