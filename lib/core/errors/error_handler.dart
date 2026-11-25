import 'package:firebase_core/firebase_core.dart';

import 'app_exception.dart';
import 'failure.dart';

/// Maps low-level exceptions into standardized [Failure] objects.
abstract final class ErrorHandler {
  static Failure handle(Object error) {
    if (error is AppException) {
      return Failure(message: error.message, code: error.code);
    }
    if (error is FirebaseException) {
      return Failure(
        message: error.message ?? 'A Firebase service error occurred.',
        code: error.code,
      );
    }
    return Failure(message: error.toString(), code: 'unexpected_error');
  }
}
