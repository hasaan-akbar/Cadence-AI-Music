/// Base class for all domain and infrastructure exceptions in Cadence AI.
class AppException implements Exception {
  const AppException(
    this.message, {
    this.code,
    this.cause,
    this.statusCode,
    this.requestId,
    this.retryable,
    this.recoveryGuidance,
  });

  final String message;
  final String? code;
  final Object? cause;
  final int? statusCode;
  final String? requestId;
  final bool? retryable;
  final String? recoveryGuidance;

  @override
  String toString() =>
      'AppException(code: $code, statusCode: $statusCode, requestId: $requestId, message: $message)';
}
