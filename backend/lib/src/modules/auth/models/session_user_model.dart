/// Authenticated user and session metadata returned by session verification.
class SessionUserModel {
  const SessionUserModel({
    required this.userId,
    required this.sessionId,
    required this.email,
    required this.displayName,
    required this.role,
    required this.accountStatus,
    this.avatarUrl,
    this.isEmailVerified = false,
    this.onboardingCompleted = false,
    this.expiresAt,
  });

  final String userId;
  final String sessionId;
  final String email;
  final String displayName;
  final String role;
  final String accountStatus;
  final String? avatarUrl;
  final bool isEmailVerified;
  final bool onboardingCompleted;
  final DateTime? expiresAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'user': <String, Object?>{
      'id': userId,
      'email': email,
      'displayName': displayName,
      'role': role,
      'accountStatus': accountStatus,
      'avatarUrl': avatarUrl,
      'isEmailVerified': isEmailVerified,
      'onboardingCompleted': onboardingCompleted,
    },
    'session': <String, Object?>{
      'id': sessionId,
      'expiresAt': expiresAt?.toUtc().toIso8601String(),
    },
  };
}
