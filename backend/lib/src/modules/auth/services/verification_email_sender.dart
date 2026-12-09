import '../../../config/app_config.dart';

/// Abstraction for dispatching transactional email verification messages.
abstract interface class VerificationEmailSender {
  /// Attempts to send a verification email containing [verificationToken].
  /// Returns `true` when dispatched to a configured mail provider, or `false`
  /// when email transport is unconfigured in the current environment.
  Future<bool> sendVerificationEmail({
    required String toEmail,
    required String displayName,
    required String verificationToken,
    required DateTime expiresAt,
  });
}

/// Default verification email sender backed by [EmailConfig].
///
/// When SMTP credentials are not configured in the environment, safely returns
/// `false` without throwing or logging raw verification tokens so registration
/// remains functional in local/test deployments.
class ConfiguredVerificationEmailSender implements VerificationEmailSender {
  const ConfiguredVerificationEmailSender(this._emailConfig);

  final EmailConfig _emailConfig;

  @override
  Future<bool> sendVerificationEmail({
    required String toEmail,
    required String displayName,
    required String verificationToken,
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
