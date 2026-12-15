/// High-level semantic failure classification used to render accurate titles,
/// icons, and recovery guidance in [AppErrorWidget] and diagnostics views.
enum FailureCategory {
  network,
  authentication,
  authorization,
  validation,
  notFound,
  rateLimit,
  server,
  playback,
  storage,
  unknown,
}

/// Represents a user-safe, sanitized failure outcome returned across
/// architectural layers (SRS §11.3).
///
/// Guarantees that internal stack traces, credentials, and database details
/// are never surfaced to end users.
class Failure {
  const Failure({
    required this.message,
    this.code,
    this.title,
    this.recoveryGuidance,
    this.requestId,
    this.retryable = true,
    this.statusCode,
    this.category = FailureCategory.unknown,
    this.occurredAt,
  });

  final String message;
  final String? code;
  final String? title;
  final String? recoveryGuidance;
  final String? requestId;
  final bool retryable;
  final int? statusCode;
  final FailureCategory category;
  final DateTime? occurredAt;

  bool get isAuthError =>
      category == FailureCategory.authentication || statusCode == 401;

  bool get isNetworkError => category == FailureCategory.network;

  bool get isServerError =>
      category == FailureCategory.server ||
      (statusCode != null && statusCode! >= 500);

  String get displayCode => (code ?? 'unexpected_error').trim().isEmpty
      ? 'UNEXPECTED_ERROR'
      : code!.trim().toUpperCase();

  String get resolvedTitle {
    if (title != null && title!.trim().isNotEmpty) return title!;
    switch (category) {
      case FailureCategory.network:
        return 'Connection Interrupted';
      case FailureCategory.authentication:
        return 'Session Expired';
      case FailureCategory.authorization:
        return 'Access Restricted';
      case FailureCategory.validation:
        return 'Invalid Request';
      case FailureCategory.notFound:
        return 'Content Unavailable';
      case FailureCategory.rateLimit:
        return 'Too Many Requests';
      case FailureCategory.server:
        return 'Service Temporarily Unavailable';
      case FailureCategory.playback:
        return 'Playback Interrupted';
      case FailureCategory.storage:
        return 'Storage Operation Failed';
      case FailureCategory.unknown:
        return 'Something Went Wrong';
    }
  }

  String get resolvedRecoveryGuidance {
    if (recoveryGuidance != null && recoveryGuidance!.trim().isNotEmpty) {
      return recoveryGuidance!;
    }
    switch (category) {
      case FailureCategory.network:
        return 'Check your Wi-Fi or mobile connection and tap Retry. Downloaded tracks remain playable in your Offline Vault.';
      case FailureCategory.authentication:
        return 'Your session has expired or is no longer valid. Sign in again to restore access to your account.';
      case FailureCategory.authorization:
        return 'This feature requires an active account entitlement or permission. Review your plan or account settings.';
      case FailureCategory.validation:
        return 'Verify the entered values and try submitting again.';
      case FailureCategory.notFound:
        return 'The requested item may have been removed or is no longer available in the catalogue.';
      case FailureCategory.rateLimit:
        return 'Wait a few moments before retrying so the service can recover.';
      case FailureCategory.server:
        return 'Cadence AI servers are temporarily unavailable. Wait a moment and retry, or check Playback Diagnostics.';
      case FailureCategory.playback:
        return 'Try retrying playback, switching to standard audio quality, or opening Playback Diagnostics.';
      case FailureCategory.storage:
        return 'Check available device storage and retry, or manage local cache in Offline & Storage Settings.';
      case FailureCategory.unknown:
        return 'Tap Retry to try again, or open Playback Diagnostics to inspect recent sanitized events.';
    }
  }

  @override
  String toString() =>
      'Failure(code: $code, category: ${category.name}, requestId: $requestId, message: $message)';
}
