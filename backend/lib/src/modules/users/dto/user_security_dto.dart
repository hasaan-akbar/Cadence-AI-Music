import '../../../shared/exceptions/api_exception.dart';

/// Validated payload for `POST /api/v1/users/me/security/change-password`.
class ChangePasswordDto {
  const ChangePasswordDto({
    required this.currentPassword,
    required this.newPassword,
  });

  static const int minPasswordLength = 8;
  static const int maxPasswordLength = 128;

  final String currentPassword;
  final String newPassword;

  factory ChangePasswordDto.fromJson(Map<String, Object?> json) {
    final current = json['currentPassword'];
    if (current is! String || current.isEmpty) {
      throw const BadRequestException(
        'currentPassword is required.',
        code: 'missing_current_password',
      );
    }

    final next = json['newPassword'];
    if (next is! String || next.length < minPasswordLength) {
      throw const BadRequestException(
        'newPassword must be at least 8 characters long.',
        code: 'weak_password',
      );
    }
    if (next.length > maxPasswordLength) {
      throw const BadRequestException(
        'newPassword must be 128 characters or fewer.',
        code: 'password_too_long',
      );
    }
    if (next == current) {
      throw const BadRequestException(
        'New password must be different from your current password.',
        code: 'password_unchanged',
      );
    }

    return ChangePasswordDto(currentPassword: current, newPassword: next);
  }
}

/// Validated payload for `DELETE /api/v1/users/me/security/account`
/// (SRS FR-AUTH-06, FR-SEC-02).
class DeleteAccountDto {
  const DeleteAccountDto({
    required this.currentPassword,
    required this.confirmation,
  });

  final String currentPassword;
  final String confirmation;

  factory DeleteAccountDto.fromJson(Map<String, Object?> json) {
    final current = json['currentPassword'];
    if (current is! String || current.isEmpty) {
      throw const BadRequestException(
        'Current password is required to delete your account.',
        code: 'missing_current_password',
      );
    }

    final confirmation = (json['confirmation'] as String?)?.trim() ?? '';
    if (confirmation != 'DELETE') {
      throw const BadRequestException(
        'Type DELETE to confirm permanent account deletion.',
        code: 'invalid_delete_confirmation',
      );
    }

    return DeleteAccountDto(
      currentPassword: current,
      confirmation: confirmation,
    );
  }
}
