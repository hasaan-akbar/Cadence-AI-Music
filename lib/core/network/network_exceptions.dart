import '../errors/app_exception.dart';

/// Exceptions originating from HTTP or socket transport operations.
class NetworkException extends AppException {
  const NetworkException(
    super.message, {
    super.code,
    super.statusCode,
    super.cause,
    super.requestId,
    super.retryable,
    super.recoveryGuidance,
  });
}

class TimeoutNetworkException extends NetworkException {
  const TimeoutNetworkException([super.message = 'The request timed out.'])
    : super(code: 'network_timeout', retryable: true);
}

class UnauthorizedNetworkException extends NetworkException {
  const UnauthorizedNetworkException([
    super.message = 'Unauthorized request.',
    String? requestId,
  ]) : super(
         code: 'unauthorized',
         statusCode: 401,
         requestId: requestId,
         retryable: false,
       );
}
