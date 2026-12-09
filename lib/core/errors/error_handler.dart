import 'app_exception.dart';
import 'failure.dart';

/// Maps low-level exceptions into standardized [Failure] objects.
abstract final class ErrorHandler {
  static Failure handle(Object error) {
    if (error is AppException) {
      return Failure(message: error.message, code: error.code);
    }
    return Failure(message: error.toString(), code: 'unexpected_error');
  }
}