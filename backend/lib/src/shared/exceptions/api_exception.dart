/// Base HTTP-aware exception for structured API error responses.
class ApiException implements Exception {
  const ApiException({
    required this.statusCode,
    required this.code,
    required this.message,
    this.details,
  });

  final int statusCode;
  final String code;
  final String message;
  final Map<String, Object?>? details;

  @override
  String toString() => 'ApiException($statusCode, $code: $message)';
}

class BadRequestException extends ApiException {
  const BadRequestException(
    String message, {
    super.code = 'bad_request',
    super.details,
  }) : super(statusCode: 400, message: message);
}

class UnauthorizedException extends ApiException {
  const UnauthorizedException([String message = 'Authentication is required.'])
    : super(statusCode: 401, code: 'unauthorized', message: message);
}

class ForbiddenException extends ApiException {
  const ForbiddenException([
    String message = 'You do not have permission to perform this action.',
  ]) : super(statusCode: 403, code: 'forbidden', message: message);

  const ForbiddenException.withCode(
    String message, {
    required super.code,
    super.details,
  }) : super(statusCode: 403, message: message);
}

class NotFoundException extends ApiException {
  const NotFoundException([
    String message = 'The requested resource was not found.',
  ]) : super(statusCode: 404, code: 'not_found', message: message);
}

class ConflictException extends ApiException {
  const ConflictException(String message, {super.code = 'conflict'})
    : super(statusCode: 409, message: message);
}

class TooManyRequestsException extends ApiException {
  const TooManyRequestsException([
    String message = 'Too many requests. Please wait a moment and try again.',
  ]) : super(statusCode: 429, code: 'rate_limited', message: message);
}

class PayloadTooLargeException extends ApiException {
  const PayloadTooLargeException([
    String message = 'The request body is too large.',
  ]) : super(statusCode: 413, code: 'payload_too_large', message: message);
}

class UnsupportedMediaTypeException extends ApiException {
  const UnsupportedMediaTypeException([
    String message = 'Content-Type must be application/json.',
  ]) : super(
         statusCode: 415,
         code: 'unsupported_media_type',
         message: message,
       );
}

class MethodNotAllowedException extends ApiException {
  const MethodNotAllowedException([
    String message = 'This HTTP method is not allowed.',
  ]) : super(statusCode: 405, code: 'method_not_allowed', message: message);
}

class ServiceUnavailableException extends ApiException {
  const ServiceUnavailableException([
    String message = 'The AI assistant service is temporarily unavailable.',
    String code = 'service_unavailable',
  ]) : super(statusCode: 503, code: code, message: message);
}

class NotImplementedException extends ApiException {
  const NotImplementedException([
    String message = 'This endpoint is not implemented yet.',
  ]) : super(statusCode: 501, code: 'not_implemented', message: message);
}
