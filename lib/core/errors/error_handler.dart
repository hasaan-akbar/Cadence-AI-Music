import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../network/network_exceptions.dart';
import '../utils/logger.dart';
import 'app_exception.dart';
import 'failure.dart';

/// Maps low-level exceptions into sanitized, user-safe [Failure] objects and
/// records redacted diagnostic entries into [AppLogger] (SRS §11.3, §16).
///
/// Never exposes raw stack traces, credentials, tokens, filesystem paths, or
/// MongoDB/database internals to end users.
abstract final class ErrorHandler {
  static final ValueNotifier<Failure?> lastFailureNotifier =
      ValueNotifier<Failure?>(null);

  static Failure? get lastFailure => lastFailureNotifier.value;

  static void clearLastFailure() {
    lastFailureNotifier.value = null;
  }

  static final RegExp _unsafeExposurePattern = RegExp(
    r'(mongodb(?:\+srv)?://|mongodarterror|mongoexception|#0\s+|'
    r'stack\s*trace|socketexception|os\s*error|errno\s*=|'
    r'bearer\s+[A-Za-z0-9\-._~+/]+=*|eyJ[A-Za-z0-9_-]{8,}\.|'
    r'[A-Za-z]:\\|/(?:Users|home|var|etc|opt)/|package:cadence_ai)',
    caseSensitive: false,
  );

  /// Sanitizes a candidate user-facing message so internal exception dumps,
  /// secrets, or infrastructure identifiers never reach the UI.
  static String sanitizeUserMessage(String raw, {required String fallback}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || _unsafeExposurePattern.hasMatch(trimmed)) {
      return fallback;
    }
    final redacted = AppLogger.redactSensitive(trimmed);
    if (redacted.contains('[REDACTED')) {
      return fallback;
    }
    return redacted;
  }

  /// Translates [error] into a structured, user-safe [Failure] with recovery
  /// guidance, correlation ID, and sanitized logging.
  static Failure handle(
    Object error, {
    StackTrace? stackTrace,
    String tag = 'CadenceAI',
    bool log = true,
  }) {
    final now = DateTime.now().toUtc();
    final Failure failure;

    if (error is Failure) {
      failure = error;
    } else if (error is UnauthorizedNetworkException) {
      failure = Failure(
        message: sanitizeUserMessage(
          error.message,
          fallback: 'Your session has expired. Please sign in again.',
        ),
        code: error.code ?? 'unauthorized',
        statusCode: 401,
        requestId: error.requestId,
        retryable: false,
        category: FailureCategory.authentication,
        occurredAt: now,
      );
    } else if (error is TimeoutNetworkException || error is TimeoutException) {
      failure = Failure(
        message: 'The request timed out while waiting for Cadence AI. Please try again.',
        code: 'network_timeout',
        statusCode: 408,
        requestId: error is AppException ? error.requestId : null,
        retryable: true,
        category: FailureCategory.network,
        occurredAt: now,
      );
    } else if (error is SocketException) {
      failure = Failure(
        message: 'Unable to reach Cadence AI right now. Check your network connection.',
        code: 'network_unreachable',
        retryable: true,
        category: FailureCategory.network,
        occurredAt: now,
      );
    } else if (error is NetworkException) {
      final category = _categoryFromStatusAndCode(
        statusCode: error.statusCode,
        code: error.code,
      );
      final defaultMsg = _defaultMessageForCategory(category);
      failure = Failure(
        message: sanitizeUserMessage(error.message, fallback: defaultMsg),
        code: error.code ?? _defaultCodeForCategory(category),
        statusCode: error.statusCode,
        requestId: error.requestId,
        retryable:
            error.retryable ??
            (category == FailureCategory.network ||
                category == FailureCategory.rateLimit ||
                category == FailureCategory.server),
        recoveryGuidance: error.recoveryGuidance,
        category: category,
        occurredAt: now,
      );
    } else if (error is AppException) {
      final category = _categoryFromStatusAndCode(
        statusCode: error.statusCode,
        code: error.code,
      );
      final defaultMsg = _defaultMessageForCategory(category);
      failure = Failure(
        message: sanitizeUserMessage(error.message, fallback: defaultMsg),
        code: error.code ?? _defaultCodeForCategory(category),
        statusCode: error.statusCode,
        requestId: error.requestId,
        retryable: error.retryable ?? true,
        recoveryGuidance: error.recoveryGuidance,
        category: category,
        occurredAt: now,
      );
    } else if (error is FormatException) {
      failure = Failure(
        message: 'Received an unexpected response format from the service.',
        code: 'invalid_response_format',
        retryable: true,
        category: FailureCategory.server,
        occurredAt: now,
      );
    } else {
      failure = Failure(
        message: 'Something went wrong while completing your request.',
        code: 'unexpected_error',
        retryable: true,
        category: FailureCategory.unknown,
        occurredAt: now,
      );
    }

    lastFailureNotifier.value = failure;
    if (log) {
      AppLogger.error(
        failure.message,
        tag: tag,
        error: error,
        stackTrace: stackTrace,
        errorCode: failure.code,
        requestId: failure.requestId,
      );
    }
    return failure;
  }

  static FailureCategory _categoryFromStatusAndCode({
    int? statusCode,
    String? code,
  }) {
    final lower = (code ?? '').trim().toLowerCase();
    if (statusCode == 401 || lower.contains('unauth')) {
      return FailureCategory.authentication;
    }
    if (statusCode == 403 ||
        lower.contains('forbid') ||
        lower.contains('entitlement')) {
      return FailureCategory.authorization;
    }
    if (statusCode == 404 || lower.contains('not_found')) {
      return FailureCategory.notFound;
    }
    if (statusCode == 429 || lower.contains('rate_limit')) {
      return FailureCategory.rateLimit;
    }
    if (statusCode == 400 ||
        statusCode == 409 ||
        statusCode == 422 ||
        lower.contains('validation') ||
        lower.contains('conflict') ||
        lower.contains('bad_request')) {
      return FailureCategory.validation;
    }
    if (lower.contains('playback') || lower.contains('audio')) {
      return FailureCategory.playback;
    }
    if (lower.contains('storage') ||
        lower.contains('download') ||
        lower.contains('disk')) {
      return FailureCategory.storage;
    }
    if (statusCode == null &&
        (lower.contains('server_unavailable') ||
            lower.contains('unavailable'))) {
      return FailureCategory.server;
    }
    if (statusCode == null ||
        statusCode == 408 ||
        lower.contains('network') ||
        lower.contains('dns') ||
        lower.contains('tls') ||
        lower.contains('insecure_transport') ||
        lower.contains('timeout') ||
        lower.contains('offline')) {
      return FailureCategory.network;
    }
    if (statusCode >= 500 ||
        lower.contains('internal') ||
        lower.contains('unavailable')) {
      return FailureCategory.server;
    }
    return FailureCategory.unknown;
  }

  static String _defaultCodeForCategory(FailureCategory category) {
    switch (category) {
      case FailureCategory.network:
        return 'network_error';
      case FailureCategory.authentication:
        return 'unauthorized';
      case FailureCategory.authorization:
        return 'forbidden';
      case FailureCategory.validation:
        return 'validation_error';
      case FailureCategory.notFound:
        return 'not_found';
      case FailureCategory.rateLimit:
        return 'rate_limited';
      case FailureCategory.server:
        return 'server_error';
      case FailureCategory.playback:
        return 'playback_error';
      case FailureCategory.storage:
        return 'storage_error';
      case FailureCategory.unknown:
        return 'unexpected_error';
    }
  }

  static String _defaultMessageForCategory(FailureCategory category) {
    switch (category) {
      case FailureCategory.network:
        return 'Unable to connect to Cadence AI right now. Please check your internet connection.';
      case FailureCategory.authentication:
        return 'Your session has expired. Please sign in again.';
      case FailureCategory.authorization:
        return 'You do not have permission to perform this action.';
      case FailureCategory.validation:
        return 'Please check your input and try again.';
      case FailureCategory.notFound:
        return 'The requested content could not be found.';
      case FailureCategory.rateLimit:
        return 'Too many requests in a short period. Please wait a moment and retry.';
      case FailureCategory.server:
        return 'Cadence AI is temporarily unavailable. Please try again shortly.';
      case FailureCategory.playback:
        return 'Audio playback was interrupted. Try reconnecting or retrying playback.';
      case FailureCategory.storage:
        return 'Could not complete the local storage operation.';
      case FailureCategory.unknown:
        return 'Something went wrong while completing your request.';
    }
  }
}
