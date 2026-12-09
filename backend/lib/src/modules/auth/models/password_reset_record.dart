/// Persisted password reset token record stored in MongoDB `password_resets`.
class PasswordResetRecord {
  const PasswordResetRecord({
    required this.resetId,
    required this.userId,
    required this.email,
    required this.tokenHash,
    required this.used,
    required this.expiresAt,
  });

  final String resetId;
  final String userId;
  final String email;
  final String tokenHash;
  final bool used;
  final DateTime expiresAt;

  bool isExpiredAt(DateTime now) => !expiresAt.isAfter(now);
}
