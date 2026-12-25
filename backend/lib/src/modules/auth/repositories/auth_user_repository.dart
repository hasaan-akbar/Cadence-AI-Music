import 'package:mongo_dart/mongo_dart.dart';

import '../../../database/database_collections.dart';
import '../../../database/mongo_connection.dart';
import '../../../shared/exceptions/api_exception.dart';
import '../models/email_verification_record.dart';
import '../models/password_reset_record.dart';
import 'session_repository.dart';

/// Persisted user credentials record loaded exclusively inside the backend
/// authentication service (never serialized to API responses).
class AuthCredentialsRecord extends AuthUserRecord {
  const AuthCredentialsRecord({
    required super.userId,
    required super.email,
    required this.passwordHash,
    required super.displayName,
    required super.role,
    required super.accountStatus,
    super.avatarUrl,
    super.isEmailVerified = false,
    super.onboardingCompleted = false,
  });

  final String passwordHash;
}

/// Persisted opaque refresh-token record stored in MongoDB `refresh_tokens`.
class RefreshTokenRecord {
  const RefreshTokenRecord({
    required this.sessionId,
    required this.userId,
    required this.tokenHash,
    required this.revoked,
    required this.expiresAt,
  });

  final String sessionId;
  final String userId;
  final String tokenHash;
  final bool revoked;
  final DateTime expiresAt;

  bool isExpiredAt(DateTime now) => !expiresAt.isAfter(now);
}

/// Repository contract for credential lookup, user registration, email
/// verification tokens, and session lifecycle persistence.
abstract interface class AuthRepositoryContract {
  Future<AuthCredentialsRecord?> findCredentialsByEmail(String normalizedEmail);

  Future<AuthCredentialsRecord> createUser({
    required String userId,
    required String normalizedEmail,
    required String passwordHash,
    required String displayName,
    required List<String> favoriteGenres,
    required DateTime acceptedTermsAt,
  });

  Future<void> createEmailVerification({
    required String verificationId,
    required String userId,
    required String normalizedEmail,
    required String tokenHash,
    required DateTime expiresAt,
  });

  Future<EmailVerificationRecord?> findEmailVerificationByTokenHash(
    String tokenHash,
  );

  Future<void> markEmailVerified({
    required String verificationId,
    required String userId,
  });

  Future<void> createPasswordReset({
    required String resetId,
    required String userId,
    required String normalizedEmail,
    required String tokenHash,
    required DateTime expiresAt,
  });

  Future<PasswordResetRecord?> findPasswordResetByTokenHash(String tokenHash);

  Future<void> completePasswordReset({
    required String resetId,
    required String userId,
    required String newPasswordHash,
  });

  Future<void> createSession({
    required String sessionId,
    required String userId,
    required DateTime expiresAt,
    required String refreshTokenHash,
  });

  Future<void> revokeSession(String sessionId);

  Future<RefreshTokenRecord?> findRefreshTokenByHash(String tokenHash);

  Future<AuthSessionRecord?> findSessionById(String sessionId);

  Future<AuthUserRecord?> findUserById(String userId);

  Future<void> rotateRefreshToken({
    required String sessionId,
    required String userId,
    required String previousTokenHash,
    required String newTokenHash,
    required DateTime expiresAt,
  });
}

/// MongoDB implementation reusing `users`, `sessions`, `refresh_tokens`, and
/// `email_verifications`.
class MongoAuthRepository implements AuthRepositoryContract {
  const MongoAuthRepository(this._connection);

  final MongoConnection _connection;

  static const ConflictException _duplicateEmailException = ConflictException(
    'An account already exists for this email.',
    code: 'email_already_in_use',
  );

  @override
  Future<AuthCredentialsRecord?> findCredentialsByEmail(
    String normalizedEmail,
  ) async {
    await _connection.ensureConnected();
    final users = await _connection.getCollection(DatabaseCollections.users);
    final doc = await users.findOne(where.eq('email', normalizedEmail));
    if (doc == null) return null;

    final passwordHash = doc['passwordHash'];
    if (passwordHash is! String || passwordHash.isEmpty) {
      return null;
    }

    return AuthCredentialsRecord(
      userId: (doc['userId'] as String?) ?? '',
      email: (doc['email'] as String?) ?? normalizedEmail,
      passwordHash: passwordHash,
      displayName: (doc['displayName'] as String?) ?? '',
      role: (doc['role'] as String?) ?? 'listener',
      accountStatus: (doc['accountStatus'] as String?) ?? 'active',
      avatarUrl: doc['avatarUrl'] as String?,
      isEmailVerified: (doc['isEmailVerified'] as bool?) ?? false,
      onboardingCompleted: (doc['onboardingCompleted'] as bool?) ?? false,
    );
  }

  @override
  Future<AuthCredentialsRecord> createUser({
    required String userId,
    required String normalizedEmail,
    required String passwordHash,
    required String displayName,
    required List<String> favoriteGenres,
    required DateTime acceptedTermsAt,
  }) async {
    await _connection.ensureConnected();
    final users = await _connection.getCollection(DatabaseCollections.users);
    final now = DateTime.now().toUtc();

    final document = <String, Object?>{
      'userId': userId,
      'email': normalizedEmail,
      'passwordHash': passwordHash,
      'displayName': displayName,
      'role': 'listener',
      'accountStatus': 'active',
      'avatarUrl': null,
      'isEmailVerified': false,
      'onboardingCompleted': false,
      'acceptedTermsAt': acceptedTermsAt.toUtc(),
      'preferences': <String, Object?>{
        'favoriteGenres': favoriteGenres,
        'preferredLanguage': 'en',
        'darkMode': true,
      },
      'createdAt': now,
      'updatedAt': now,
    };

    try {
      final result = await users.insertOne(document);
      if (!result.isSuccess) {
        final code = result.writeError?.code;
        if (code == 11000) {
          throw _duplicateEmailException;
        }
        throw const ApiException(
          statusCode: 500,
          code: 'user_creation_failed',
          message: 'Unable to create user account.',
        );
      }
    } on MongoDartError catch (e) {
      if (e.mongoCode == 11000 || e.message.contains('E11000')) {
        throw _duplicateEmailException;
      }
      rethrow;
    }

    return AuthCredentialsRecord(
      userId: userId,
      email: normalizedEmail,
      passwordHash: passwordHash,
      displayName: displayName,
      role: 'listener',
      accountStatus: 'active',
      isEmailVerified: false,
      onboardingCompleted: false,
    );
  }

  @override
  Future<void> createEmailVerification({
    required String verificationId,
    required String userId,
    required String normalizedEmail,
    required String tokenHash,
    required DateTime expiresAt,
  }) async {
    final now = DateTime.now().toUtc();
    final verifications = await _connection.getCollection(
      DatabaseCollections.emailVerifications,
    );
    await verifications.insertOne(<String, Object?>{
      'verificationId': verificationId,
      'userId': userId,
      'email': normalizedEmail,
      'tokenHash': tokenHash,
      'used': false,
      'createdAt': now,
      'expiresAt': expiresAt.toUtc(),
    });
  }

  @override
  Future<EmailVerificationRecord?> findEmailVerificationByTokenHash(
    String tokenHash,
  ) async {
    final verifications = await _connection.getCollection(
      DatabaseCollections.emailVerifications,
    );
    final doc = await verifications.findOne(where.eq('tokenHash', tokenHash));
    if (doc == null) return null;

    final rawExpires = doc['expiresAt'];
    final expiresAt = rawExpires is DateTime
        ? rawExpires.toUtc()
        : (rawExpires is String
              ? DateTime.tryParse(rawExpires)?.toUtc()
              : null);
    if (expiresAt == null) return null;

    return EmailVerificationRecord(
      verificationId: (doc['verificationId'] as String?) ?? '',
      userId: (doc['userId'] as String?) ?? '',
      email: (doc['email'] as String?) ?? '',
      tokenHash: (doc['tokenHash'] as String?) ?? tokenHash,
      used: (doc['used'] as bool?) ?? false,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<void> markEmailVerified({
    required String verificationId,
    required String userId,
  }) async {
    final now = DateTime.now().toUtc();
    final verifications = await _connection.getCollection(
      DatabaseCollections.emailVerifications,
    );
    await verifications.updateOne(
      where.eq('verificationId', verificationId),
      modify.set('used', true).set('usedAt', now),
    );

    final users = await _connection.getCollection(DatabaseCollections.users);
    await users.updateOne(
      where.eq('userId', userId),
      modify.set('isEmailVerified', true).set('updatedAt', now),
    );
  }

  @override
  Future<void> createPasswordReset({
    required String resetId,
    required String userId,
    required String normalizedEmail,
    required String tokenHash,
    required DateTime expiresAt,
  }) async {
    final now = DateTime.now().toUtc();
    final resets = await _connection.getCollection(DatabaseCollections.passwordResets);

    // Invalidate any prior unused reset tokens for this account so only the
    // latest issued recovery link remains valid.
    await resets.updateMany(
      where.eq('userId', userId).eq('used', false),
      modify.set('used', true).set('invalidatedAt', now),
    );

    await resets.insertOne(<String, Object?>{
      'resetId': resetId,
      'userId': userId,
      'email': normalizedEmail,
      'tokenHash': tokenHash,
      'used': false,
      'createdAt': now,
      'expiresAt': expiresAt.toUtc(),
    });
  }

  @override
  Future<PasswordResetRecord?> findPasswordResetByTokenHash(
    String tokenHash,
  ) async {
    final resets = await _connection.getCollection(DatabaseCollections.passwordResets);
    final doc = await resets.findOne(where.eq('tokenHash', tokenHash));
    if (doc == null) return null;

    final rawExpires = doc['expiresAt'];
    final expiresAt = rawExpires is DateTime
        ? rawExpires.toUtc()
        : (rawExpires is String
              ? DateTime.tryParse(rawExpires)?.toUtc()
              : null);
    if (expiresAt == null) return null;

    return PasswordResetRecord(
      resetId: (doc['resetId'] as String?) ?? '',
      userId: (doc['userId'] as String?) ?? '',
      email: (doc['email'] as String?) ?? '',
      tokenHash: (doc['tokenHash'] as String?) ?? tokenHash,
      used: (doc['used'] as bool?) ?? false,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<void> completePasswordReset({
    required String resetId,
    required String userId,
    required String newPasswordHash,
  }) async {
    final now = DateTime.now().toUtc();

    final users = await _connection.getCollection(DatabaseCollections.users);
    await users.updateOne(
      where.eq('userId', userId),
      modify.set('passwordHash', newPasswordHash).set('updatedAt', now),
    );

    final resets = await _connection.getCollection(DatabaseCollections.passwordResets);
    await resets.updateOne(
      where.eq('resetId', resetId),
      modify.set('used', true).set('usedAt', now),
    );

    // Revoke all active sessions & refresh tokens after a password change.
    final sessions = await _connection.getCollection(DatabaseCollections.sessions);
    await sessions.updateMany(
      where.eq('userId', userId).eq('revoked', false),
      modify.set('revoked', true).set('revokedAt', now),
    );

    final refreshTokens = await _connection.getCollection(
      DatabaseCollections.refreshTokens,
    );
    await refreshTokens.updateMany(
      where.eq('userId', userId).eq('revoked', false),
      modify.set('revoked', true).set('revokedAt', now),
    );
  }

  @override
  Future<void> createSession({
    required String sessionId,
    required String userId,
    required DateTime expiresAt,
    required String refreshTokenHash,
  }) async {
    await _connection.ensureConnected();
    final now = DateTime.now().toUtc();
    final sessions = await _connection.getCollection(DatabaseCollections.sessions);
    await sessions.insertOne(<String, Object?>{
      'sessionId': sessionId,
      'userId': userId,
      'revoked': false,
      'createdAt': now,
      'expiresAt': expiresAt.toUtc(),
    });

    final refreshTokens = await _connection.getCollection(
      DatabaseCollections.refreshTokens,
    );
    await refreshTokens.insertOne(<String, Object?>{
      'sessionId': sessionId,
      'userId': userId,
      'tokenHash': refreshTokenHash,
      'revoked': false,
      'createdAt': now,
      'expiresAt': expiresAt.toUtc(),
    });
  }

  @override
  Future<void> revokeSession(String sessionId) async {
    await _connection.ensureConnected();
    final now = DateTime.now().toUtc();
    final sessions = await _connection.getCollection(DatabaseCollections.sessions);
    await sessions.updateOne(
      where.eq('sessionId', sessionId),
      modify.set('revoked', true).set('revokedAt', now),
    );

    final refreshTokens = await _connection.getCollection(
      DatabaseCollections.refreshTokens,
    );
    await refreshTokens.updateMany(
      where.eq('sessionId', sessionId),
      modify.set('revoked', true).set('revokedAt', now),
    );
  }

  @override
  Future<RefreshTokenRecord?> findRefreshTokenByHash(String tokenHash) async {
    await _connection.ensureConnected();
    final refreshTokens = await _connection.getCollection(
      DatabaseCollections.refreshTokens,
    );
    final doc = await refreshTokens.findOne(where.eq('tokenHash', tokenHash));
    if (doc == null) return null;

    final rawExpires = doc['expiresAt'];
    final expiresAt = rawExpires is DateTime
        ? rawExpires.toUtc()
        : (rawExpires is String
              ? DateTime.tryParse(rawExpires)?.toUtc()
              : null);
    if (expiresAt == null) return null;

    return RefreshTokenRecord(
      sessionId: (doc['sessionId'] as String?) ?? '',
      userId: (doc['userId'] as String?) ?? '',
      tokenHash: (doc['tokenHash'] as String?) ?? tokenHash,
      revoked: (doc['revoked'] as bool?) ?? false,
      expiresAt: expiresAt,
    );
  }

  @override
  Future<AuthSessionRecord?> findSessionById(String sessionId) async {
    await _connection.ensureConnected();
    final sessions = await _connection.getCollection(DatabaseCollections.sessions);
    final doc = await sessions.findOne(where.eq('sessionId', sessionId));
    if (doc == null) return null;

    final rawExpires = doc['expiresAt'];
    final expiresAt = rawExpires is DateTime
        ? rawExpires.toUtc()
        : (rawExpires is String
              ? DateTime.tryParse(rawExpires)?.toUtc()
              : null);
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
    final users = await _connection.getCollection(DatabaseCollections.users);
    final doc = await users.findOne(where.eq('userId', userId));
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

  @override
  Future<void> rotateRefreshToken({
    required String sessionId,
    required String userId,
    required String previousTokenHash,
    required String newTokenHash,
    required DateTime expiresAt,
  }) async {
    await _connection.ensureConnected();
    final now = DateTime.now().toUtc();
    final refreshTokens = await _connection.getCollection(
      DatabaseCollections.refreshTokens,
    );
    final updateResult = await refreshTokens.updateOne(
      where.eq('tokenHash', previousTokenHash).eq('revoked', false),
      modify.set('revoked', true).set('revokedAt', now),
    );
    if (updateResult.nModified != 1) {
      await revokeSession(sessionId);
      throw const UnauthorizedException(
        'Refresh token has already been used or revoked.',
      );
    }
    await refreshTokens.insertOne(<String, Object?>{
      'sessionId': sessionId,
      'userId': userId,
      'tokenHash': newTokenHash,
      'revoked': false,
      'createdAt': now,
      'expiresAt': expiresAt.toUtc(),
    });
    final sessions = await _connection.getCollection(DatabaseCollections.sessions);
    await sessions.updateOne(
      where.eq('sessionId', sessionId),
      modify.set('lastRefreshedAt', now),
    );
  }
}
