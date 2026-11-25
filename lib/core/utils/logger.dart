import 'dart:developer' as developer;

/// Structured application logger wrapping `dart:developer`.
abstract final class AppLogger {
  static void info(String message, {String tag = 'CadenceAI'}) {
    developer.log(message, name: tag);
  }

  static void warning(String message, {String tag = 'CadenceAI'}) {
    developer.log('[WARN] $message', name: tag);
  }

  static void error(
    String message, {
    String tag = 'CadenceAI',
    Object? error,
    StackTrace? stackTrace,
  }) {
    developer.log(message, name: tag, error: error, stackTrace: stackTrace);
  }
}
