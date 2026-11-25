import '../errors/app_exception.dart';

/// Exceptions originating from HTTP or socket transport operations.
class NetworkException extends AppException {
  const NetworkException(
    super.message, {
    super.code,
    this.statusCode,
    super.cause,
  });

  final int? statusCode;
}

class TimeoutNetworkException extends NetworkException {
  const TimeoutNetworkException([super.message = 'The request timed out.'])
    : super(code: 'network_timeout');
}

class UnauthorizedNetworkException extends NetworkException {
  const UnauthorizedNetworkException([super.message = 'Unauthorized request.'])
    : super(code: 'unauthorized', statusCode: 401);
}
