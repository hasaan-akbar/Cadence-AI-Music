import '../../../shared/exceptions/api_exception.dart';
import '../../auth/services/password_hash_service.dart';
import '../dto/user_security_dto.dart';
import '../models/user_security_model.dart';
import '../repositories/user_security_repository.dart';

/// Business logic for authenticated account security controls, session
/// revocation, sanitized data export, and confirmed account deletion
/// (SRS FR-AUTH-06, FR-SEC-01, FR-SEC-02, §12.1–12.4).
class UserSecurityService {
  const UserSecurityService({
    required this.repository,
    required this.passwordHashService,
  });

  final UserSecurityRepository repository;
  final PasswordHashService passwordHashService;

  Future<UserSecurityOverviewModel> getSecurityOverview({
    required String userId,
    required String? currentSessionId,
  }) async {
    final account = await repository.findSecurityAccount(userId);
    if (account == null) {
      throw const NotFoundException('Authenticated user account not found.');
    }

    final sessions = await repository.listActiveSessions(
      userId: userId,
      currentSessionId: currentSessionId,
    );

    return UserSecurityOverviewModel(
      userId: account.userId,
      email: account.email,
      isEmailVerified: account.isEmailVerified,
      accountStatus: account.accountStatus,
      sessions: sessions,
      passwordUpdatedAt: account.passwordUpdatedAt,
      createdAt: account.createdAt,
    );
  }

  Future<Map<String, Object?>> changePassword({
    required String userId,
    required String? currentSessionId,
    required ChangePasswordDto dto,
  }) async {
    final account = await repository.findSecurityAccount(userId);
    if (account == null) {
      throw const NotFoundException('Authenticated user account not found.');
    }

    final matches = await passwordHashService.verifyPassword(
      password: dto.currentPassword,
      encodedHash: account.passwordHash,
    );
    if (!matches) {
      throw const UnauthorizedException('Current password is incorrect.');
    }

    final newHash = await passwordHashService.hashPassword(dto.newPassword);
    await repository.updatePasswordAndRevokeOthers(
      userId: userId,
      newPasswordHash: newHash,
      keepSessionId: currentSessionId,
    );

    return <String, Object?>{
      'passwordUpdated': true,
      'otherSessionsRevoked': true,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
    };
  }

  Future<Map<String, Object?>> revokeSession({
    required String userId,
    required String? currentSessionId,
    required String targetSessionId,
  }) async {
    final normalized = targetSessionId.trim();
    if (normalized.isEmpty) {
      throw const BadRequestException('sessionId is required.');
    }
    if (currentSessionId != null && normalized == currentSessionId) {
      throw const BadRequestException(
        'Use Log Out to end your current session.',
        code: 'cannot_revoke_current_session',
      );
    }

    final revoked = await repository.revokeOwnedSession(
      userId: userId,
      sessionId: normalized,
    );
    if (!revoked) {
      throw const NotFoundException('Active session not found.');
    }

    return <String, Object?>{'sessionId': normalized, 'revoked': true};
  }

  Future<Map<String, Object?>> revokeOtherSessions({
    required String userId,
    required String? currentSessionId,
  }) async {
    final count = await repository.revokeOtherSessions(
      userId: userId,
      keepSessionId: currentSessionId,
    );
    return <String, Object?>{'revokedCount': count};
  }

  Future<AccountDataExportModel> exportAccountData(String userId) async {
    final bundle = await repository.buildAccountDataExport(userId);
    if (bundle == null) {
      throw const NotFoundException('Authenticated user account not found.');
    }
    return bundle;
  }

  Future<Map<String, Object?>> clearListeningHistory(String userId) async {
    final clearedCount = await repository.clearListeningHistory(userId);
    return <String, Object?>{
      'clearedCount': clearedCount,
      'clearedAt': DateTime.now().toUtc().toIso8601String(),
    };
  }

  Future<Map<String, Object?>> clearSearchHistory(String userId) async {
    final clearedCount = await repository.clearSearchHistory(userId);
    return <String, Object?>{
      'clearedCount': clearedCount,
      'clearedAt': DateTime.now().toUtc().toIso8601String(),
    };
  }

  Future<Map<String, Object?>> deleteAccount({
    required String userId,
    required DeleteAccountDto dto,
  }) async {
    final account = await repository.findSecurityAccount(userId);
    if (account == null) {
      throw const NotFoundException('Authenticated user account not found.');
    }

    final matches = await passwordHashService.verifyPassword(
      password: dto.currentPassword,
      encodedHash: account.passwordHash,
    );
    if (!matches) {
      throw const UnauthorizedException('Current password is incorrect.');
    }

    await repository.deleteAccountAndUserData(userId);
    return <String, Object?>{
      'deleted': true,
      'deletedAt': DateTime.now().toUtc().toIso8601String(),
    };
  }
}
