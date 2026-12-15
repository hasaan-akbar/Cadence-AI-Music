/// Sanitized active session metadata returned by `GET /api/v1/users/me/security`.
class ActiveSessionModel {
  const ActiveSessionModel({
    required this.sessionId,
    required this.isCurrent,
    required this.label,
    required this.createdAt,
    required this.expiresAt,
  });

  final String sessionId;
  final bool isCurrent;
  final String label;
  final DateTime createdAt;
  final DateTime expiresAt;

  factory ActiveSessionModel.fromMap(Map<String, dynamic> map) {
    final now = DateTime.now().toUtc();
    return ActiveSessionModel(
      sessionId: (map['sessionId'] as String?) ?? '',
      isCurrent: (map['isCurrent'] as bool?) ?? false,
      label: (map['label'] as String?) ?? 'Authenticated Session',
      createdAt: _parseDate(map['createdAt']) ?? now,
      expiresAt: _parseDate(map['expiresAt']) ?? now,
    );
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }
}

/// Authenticated user's security posture & active sessions returned by
/// `GET /api/v1/users/me/security` (SRS FR-SEC-01, FR-SEC-02, Screen 39).
class SecurityOverviewModel {
  const SecurityOverviewModel({
    required this.userId,
    required this.email,
    required this.isEmailVerified,
    required this.accountStatus,
    required this.passwordHashAlgorithm,
    required this.sessions,
    this.passwordUpdatedAt,
    this.createdAt,
  });

  final String userId;
  final String email;
  final bool isEmailVerified;
  final String accountStatus;
  final String passwordHashAlgorithm;
  final List<ActiveSessionModel> sessions;
  final DateTime? passwordUpdatedAt;
  final DateTime? createdAt;

  int get activeSessionsCount => sessions.length;
  int get otherSessionsCount => sessions.where((s) => !s.isCurrent).length;

  factory SecurityOverviewModel.fromMap(Map<String, dynamic> map) {
    final rawSessions = map['sessions'];
    final sessions = rawSessions is List
        ? rawSessions
              .whereType<Map>()
              .map(
                (item) =>
                    ActiveSessionModel.fromMap(Map<String, dynamic>.from(item)),
              )
              .toList(growable: false)
        : const <ActiveSessionModel>[];

    return SecurityOverviewModel(
      userId: (map['userId'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      isEmailVerified: (map['isEmailVerified'] as bool?) ?? false,
      accountStatus: (map['accountStatus'] as String?) ?? 'active',
      passwordHashAlgorithm:
          (map['passwordHashAlgorithm'] as String?) ?? 'Argon2id',
      sessions: sessions,
      passwordUpdatedAt: ActiveSessionModel._parseDate(
        map['passwordUpdatedAt'],
      ),
      createdAt: ActiveSessionModel._parseDate(map['createdAt']),
    );
  }
}
