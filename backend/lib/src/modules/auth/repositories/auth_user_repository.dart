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
    final users = _connection.collection(DatabaseCollections.users);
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
    final users = _connection.collection(DatabaseCollections.users);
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
    final verifications = _connection.collection(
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
    final verifications = _connection.collection(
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
    final verifications = _connection.collection(
      DatabaseCollections.emailVerifications,
    );
    await verifications.updateOne(
      where.eq('verificationId', verificationId),
      modify.set('used', true).set('usedAt', now),
    );

    final users = _connection.collection(DatabaseCollections.users);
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
    final resets = _connection.collection(DatabaseCollections.passwordResets);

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
    final resets = _connection.collection(DatabaseCollections.passwordResets);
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

    final users = _connection.collection(DatabaseCollections.users);
    await users.updateOne(
      where.eq('userId', userId),
      modify.set('passwordHash', newPasswordHash).set('updatedAt', now),
    );

    final resets = _connection.collection(DatabaseCollections.passwordResets);
    await resets.updateOne(
      where.eq('resetId', resetId),
      modify.set('used', true).set('usedAt', now),
    );

    // Revoke all active sessions & refresh tokens after a password change.
    final sessions = _connection.collection(DatabaseCollections.sessions);
    await sessions.updateMany(
      where.eq('userId', userId).eq('revoked', false),
      modify.set('revoked', true).set('revokedAt', now),
    );

    final refreshTokens = _connection.collection(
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
    final now = DateTime.now().toUtc();
    final sessions = _connection.collection(DatabaseCollections.sessions);
    await sessions.insertOne(<String, Object?>{
      'sessionId': sessionId,
      'userId': userId,
      'revoked': false,
      'createdAt': now,
      'expiresAt': expiresAt.toUtc(),
    });

    final refreshTokens = _connection.collection(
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
    final now = DateTime.now().toUtc();
    final sessions = _connection.collection(DatabaseCollections.sessions);
    await sessions.updateOne(
      where.eq('sessionId', sessionId),
      modify.set('revoked', true).set('revokedAt', now),
    );

    final refreshTokens = _connection.collection(
      DatabaseCollections.refreshTokens,
    );
    await refreshTokens.updateMany(
      where.eq('sessionId', sessionId),
      modify.set('revoked', true).set('revokedAt', now),
    );
  }
}
