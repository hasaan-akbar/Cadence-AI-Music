import '../models/security_models.dart';
import '../services/security_service.dart';

/// Repository coordinating account security reads, credential rotation, session
/// revocation, data export, and account deletion through [SecurityService].
class SecurityRepository {
  SecurityRepository({SecurityService? service})
    : _service = service ?? SecurityService();

  final SecurityService _service;

  Future<SecurityOverviewModel> getSecurityOverview({
    required String accessToken,
  }) async {
    final data = await _service.fetchSecurityOverview(accessToken: accessToken);
    return SecurityOverviewModel.fromMap(data);
  }

  Future<void> changePassword({
    required String accessToken,
    required String currentPassword,
    required String newPassword,
  }) async {
    await _service.changePassword(
      accessToken: accessToken,
      currentPassword: currentPassword,
      newPassword: newPassword,
    );
  }

  Future<void> revokeSession({
    required String accessToken,
    required String sessionId,
  }) async {
    await _service.revokeSession(
      accessToken: accessToken,
      sessionId: sessionId,
    );
  }

  Future<int> revokeOtherSessions({required String accessToken}) async {
    final data = await _service.revokeOtherSessions(accessToken: accessToken);
    final raw = data['revokedCount'];
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    return 0;
  }

  Future<Map<String, dynamic>> exportAccountData({
    required String accessToken,
  }) {
    return _service.exportAccountData(accessToken: accessToken);
  }

  Future<void> deleteAccount({
    required String accessToken,
    required String currentPassword,
    required String confirmation,
  }) async {
    await _service.deleteAccount(
      accessToken: accessToken,
      currentPassword: currentPassword,
      confirmation: confirmation,
    );
  }
}
