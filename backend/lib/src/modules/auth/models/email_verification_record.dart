/// Persisted email verification token record stored in `email_verifications`.
class EmailVerificationRecord {
  const EmailVerificationRecord({
    required this.verificationId,
    required this.userId,
    required this.email,
    required this.tokenHash,
    required this.used,
    required this.expiresAt,
  });

  final String verificationId;
  final String userId;
  final String email;
  final String tokenHash;
  final bool used;
  final DateTime expiresAt;

  bool isExpiredAt(DateTime now) => !expiresAt.isAfter(now);
}
