import 'session_user_model.dart';

/// Response payload returned by `POST /api/v1/auth/login` and
/// `POST /api/v1/auth/register`.
class AuthTokensModel {
  const AuthTokensModel({
    required this.sessionUser,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresInSeconds,
    this.emailVerificationStatus,
    this.verificationEmailDispatched,
  });

  final SessionUserModel sessionUser;
  final String accessToken;
  final String refreshToken;
  final int expiresInSeconds;
  final String? emailVerificationStatus;
  final bool? verificationEmailDispatched;

  Map<String, Object?> toJson() => <String, Object?>{
    ...sessionUser.toJson(),
    'tokens': <String, Object?>{
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'tokenType': 'Bearer',
      'expiresIn': expiresInSeconds,
    },
    if (emailVerificationStatus != null)
      'emailVerification': <String, Object?>{
        'status': emailVerificationStatus,
        if (verificationEmailDispatched != null)
          'emailDispatched': verificationEmailDispatched,
      },
  };
}
