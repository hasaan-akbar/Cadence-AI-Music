import 'user_model.dart';

/// Structured authentication response returned by `POST /api/v1/auth/login`
/// and `POST /api/v1/auth/register`.
class AuthSessionResult {
  const AuthSessionResult({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
    required this.sessionId,
    this.expiresAt,
    this.emailVerificationStatus,
    this.verificationEmailDispatched = false,
  });

  final UserModel user;
  final String accessToken;
  final String refreshToken;
  final String sessionId;
  final DateTime? expiresAt;
  final String? emailVerificationStatus;
  final bool verificationEmailDispatched;

  factory AuthSessionResult.fromResponse(Map<String, dynamic> response) {
    final data = response['data'];
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Missing authentication payload data.');
    }
    final rawUser = data['user'];
    final rawTokens = data['tokens'];
    final rawSession = data['session'];
    final rawVerification = data['emailVerification'];
    if (rawUser is! Map<String, dynamic> ||
        rawTokens is! Map<String, dynamic>) {
      throw const FormatException('Invalid authentication response structure.');
    }

    final accessToken = rawTokens['accessToken'] as String? ?? '';
    final refreshToken = rawTokens['refreshToken'] as String? ?? '';
    if (accessToken.isEmpty) {
      throw const FormatException('Missing access token in auth response.');
    }

    final sessionId = rawSession is Map<String, dynamic>
        ? (rawSession['id'] as String? ?? '')
        : '';
    final rawExpires = rawSession is Map<String, dynamic>
        ? rawSession['expiresAt'] as String?
        : null;
    final verificationStatus = rawVerification is Map<String, dynamic>
        ? rawVerification['status'] as String?
        : null;
    final verificationDispatched = rawVerification is Map<String, dynamic>
        ? (rawVerification['emailDispatched'] as bool? ?? false)
        : false;

    return AuthSessionResult(
      user: UserModel.fromMap(rawUser),
      accessToken: accessToken,
      refreshToken: refreshToken,
      sessionId: sessionId,
      expiresAt: rawExpires != null ? DateTime.tryParse(rawExpires) : null,
      emailVerificationStatus: verificationStatus,
      verificationEmailDispatched: verificationDispatched,
    );
  }
}
