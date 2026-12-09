import '../../../config/app_config.dart';

/// Abstraction for dispatching transactional password recovery emails.
abstract interface class PasswordResetEmailSender {
  /// Dispatches a password recovery email containing [resetToken] to [toEmail].
  /// Returns `true` if sent through a configured transport, or `false` when
  /// email transport is unconfigured in the current environment.
  Future<bool> sendPasswordResetEmail({
    required String toEmail,
    required String displayName,
    required String resetToken,
    required DateTime expiresAt,
  });
}

/// Default password recovery email sender backed by [EmailConfig].
///
/// Never logs raw reset tokens or throws when SMTP credentials are absent in
/// local/test deployments so recovery token persistence remains testable.
class ConfiguredPasswordResetEmailSender implements PasswordResetEmailSender {
  const ConfiguredPasswordResetEmailSender(this._emailConfig);

  final EmailConfig _emailConfig;

  @override
  Future<bool> sendPasswordResetEmail({
    required String toEmail,
    required String displayName,
    required String resetToken,
    required DateTime expiresAt,
  }) async {
    if (!_emailConfig.isConfigured) {
      return false;
    }
    // SMTP transport integration point; returns false until SMTP client
    // delivery is enabled for the deployment environment.
    return false;
  }
}
