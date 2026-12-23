import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';

/// Persisted session record stored in MongoDB `sessions`.
class AuthSessionRecord {
  const AuthSessionRecord({
    required this.sessionId,
    required this.userId,
    required this.revoked,
    required this.expiresAt,
  });

  final String sessionId;
  final String userId;
  final bool revoked;
  final DateTime expiresAt;

  bool isExpiredAt(DateTime now) => !expiresAt.isAfter(now);
}

/// Persisted user account summary stored in MongoDB `users`.
class AuthUserRecord {
  const AuthUserRecord({
    required this.userId,
    required this.email,
    required this.displayName,
    required this.role,
    required this.accountStatus,
    this.avatarUrl,
    this.isEmailVerified = false,
    this.onboardingCompleted = false,
  });

  final String userId;
  final String email;
  final String displayName;
  final String role;
  final String accountStatus;
  final String? avatarUrl;
  final bool isEmailVerified;
  final bool onboardingCompleted;

  bool get isActive => accountStatus.toLowerCase() == 'active';
}

/// Repository contract for reading session and account records during
/// authentication checks.
abstract interface class SessionRepository {
  Future<AuthSessionRecord?> findSessionById(String sessionId);
  Future<AuthUserRecord?> findUserById(String userId);
}

/// MongoDB implementation of [SessionRepository] backed by `mongo_dart`.
class MongoSessionRepository implements SessionRepository {
  const MongoSessionRepository(this._connection);

  final MongoConnection _connection;

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async {
    await _connection.ensureConnected();
    final collection = await _connection.getCollection(DatabaseCollections.sessions);
    final doc = await collection.findOne(where.eq('sessionId', sessionId));
    if (doc == null) return null;

    final expiresAt = _parseDateTime(doc['expiresAt']);
    if (expiresAt == null) return null;

    return AuthSessionRecord(
      sessionId: (doc['sessionId'] as String?) ?? sessionId,
      userId: (doc['userId'] as String?) ?? '',
      revoked: (doc['revoked'] as bool?) ?? false,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<AuthUserRecord?> findUserById(String userId) async {
    await _connection.ensureConnected();
    final collection = await _connection.getCollection(DatabaseCollections.users);
    final doc = await collection.findOne(where.eq('userId', userId));
    if (doc == null) return null;

    return AuthUserRecord(
      userId: (doc['userId'] as String?) ?? userId,
      email: (doc['email'] as String?) ?? '',
      displayName: (doc['displayName'] as String?) ?? '',
      role: (doc['role'] as String?) ?? 'listener',
      accountStatus: (doc['accountStatus'] as String?) ?? 'active',
      avatarUrl: doc['avatarUrl'] as String?,
      isEmailVerified: (doc['isEmailVerified'] as bool?) ?? false,
      onboardingCompleted: (doc['onboardingCompleted'] as bool?) ?? false,
    );
  }

  static DateTime? _parseDateTime(Object? value) {
    if (value is DateTime) return value.toUtc();
    if (value is String) return DateTime.tryParse(value)?.toUtc();
    return null;
  }
}
