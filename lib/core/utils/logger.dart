import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

/// Severity level for an in-memory sanitized diagnostic log entry.
enum DiagnosticLogLevel { info, warning, error }

/// Immutable, redacted diagnostic event captured by [AppLogger] for safe
/// display and export in [PlaybackDiagnosticsScreen] (SRS §11.3, §12.2, §16).
class DiagnosticLogEntry {
  const DiagnosticLogEntry({
    required this.timestamp,
    required this.level,
    required this.tag,
    required this.message,
    this.errorCode,
    this.requestId,
  });

  final DateTime timestamp;
  final DiagnosticLogLevel level;
  final String tag;
  final String message;
  final String? errorCode;
  final String? requestId;

  String get formattedTime {
    final local = timestamp.toLocal();
    final h = local.hour.toString().padLeft(2, '0');
    final m = local.minute.toString().padLeft(2, '0');
    final s = local.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String toLine() {
    final levelTag = switch (level) {
      DiagnosticLogLevel.info => 'INFO',
      DiagnosticLogLevel.warning => 'WARN',
      DiagnosticLogLevel.error => 'ERR',
    };
    final meta = <String>[
      if (errorCode != null && errorCode!.isNotEmpty) 'code=$errorCode',
      if (requestId != null && requestId!.isNotEmpty) 'req=$requestId',
    ];
    final metaSuffix = meta.isNotEmpty ? ' (${meta.join(', ')})' : '';
    return '[$formattedTime] [$levelTag] $tag: $message$metaSuffix';
  }
}

/// Structured application logger wrapping `dart:developer` with a bounded,
/// automatically redacted in-memory ring buffer for error & playback
/// diagnostics.
///
/// Guarantees that JWTs, Bearer headers, passwords, API keys, emails, stack
/// traces, local file paths, and database connection strings are never stored
/// or exposed in diagnostics (SRS §11.3, §16).
abstract final class AppLogger {
  static const int maxBufferedEntries = 120;

  static final List<DiagnosticLogEntry> _buffer = <DiagnosticLogEntry>[];
  static final ValueNotifier<int> revisionNotifier = ValueNotifier<int>(0);

  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );
  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}',
  );
  static final RegExp _secretKvPattern = RegExp(
    r'(password|passwd|secret|token|authorization|cookie|api[_-]?key|refresh[_-]?token|jwt_secret)\s*[:=]\s*[^\s,;\]\}\)]+',
    caseSensitive: false,
  );
  static final RegExp _mongoUriPattern = RegExp(
    r'mongodb(?:\+srv)?://[^\s]+',
    caseSensitive: false,
  );
  static final RegExp _emailPattern = RegExp(
    r'[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}',
  );
  static final RegExp _urlQuerySecretPattern = RegExp(
    r'([?&](?:token|access_token|key|secret|sig|signature|auth)=)[^&\s]+',
    caseSensitive: false,
  );
  static final RegExp _stackFramePattern = RegExp(r'#\d+\s+[^\n]+');
  static final RegExp _localPathPattern = RegExp(
    r'(?:[A-Za-z]:\\|/(?:Users|home|var|etc|opt|tmp)/)[^\s,;\)\]]+',
  );
  static final RegExp _dbInternalPattern = RegExp(
    r'\b(?:MongoDartError|MongoException|GridFS\s+bucket|collection\s*[:=]\s*\S+|database\s*[:=]\s*\S+)\b',
    caseSensitive: false,
  );

  /// Unmodifiable snapshot of recent redacted diagnostic entries (newest last).
  static List<DiagnosticLogEntry> get recentEntries =>
      List<DiagnosticLogEntry>.unmodifiable(_buffer);

  /// Redacts credentials, tokens, secrets, MongoDB URIs, emails, stack frames,
  /// local file paths, and DB driver internals from [raw].
  static String redactSensitive(String raw) {
    var sanitized = raw.replaceAll(_bearerPattern, 'Bearer [REDACTED]');
    sanitized = sanitized.replaceAll(_jwtPattern, '[REDACTED_JWT]');
    sanitized = sanitized.replaceAllMapped(
      _secretKvPattern,
      (m) => '${m.group(1)}=[REDACTED]',
    );
    sanitized = sanitized.replaceAll(_mongoUriPattern, 'mongodb://[REDACTED]');
    sanitized = sanitized.replaceAll(_emailPattern, '[REDACTED_EMAIL]');
    sanitized = sanitized.replaceAllMapped(
      _urlQuerySecretPattern,
      (m) => '${m.group(1)}[REDACTED]',
    );
    sanitized = sanitized.replaceAll(_stackFramePattern, '[REDACTED_STACK]');
    sanitized = sanitized.replaceAll(_localPathPattern, '[REDACTED_PATH]');
    sanitized = sanitized.replaceAll(_dbInternalPattern, '[REDACTED_INTERNAL]');
    return sanitized;
  }

  static void info(
    String message, {
    String tag = 'CadenceAI',
    String? requestId,
  }) {
    final safe = redactSensitive(message);
    if (!kReleaseMode) {
      developer.log(safe, name: tag);
    }
    _record(DiagnosticLogLevel.info, tag, safe, requestId: requestId);
  }

  static void warning(
    String message, {
    String tag = 'CadenceAI',
    String? errorCode,
    String? requestId,
  }) {
    final safe = redactSensitive(message);
    if (!kReleaseMode) {
      developer.log('[WARN] $safe', name: tag);
    }
    _record(
      DiagnosticLogLevel.warning,
      tag,
      safe,
      errorCode: errorCode,
      requestId: requestId,
    );
  }

  static void error(
    String message, {
    String tag = 'CadenceAI',
    Object? error,
    StackTrace? stackTrace,
    String? errorCode,
    String? requestId,
  }) {
    final safeMessage = redactSensitive(message);
    final safeDetail = error != null
        ? redactSensitive(error.runtimeType.toString())
        : null;
    final combined = safeDetail != null
        ? '$safeMessage ($safeDetail)'
        : safeMessage;
    if (!kReleaseMode) {
      developer.log(
        safeMessage,
        name: tag,
        error: safeDetail,
        stackTrace: stackTrace,
      );
    }
    _record(
      DiagnosticLogLevel.error,
      tag,
      combined,
      errorCode: errorCode,
      requestId: requestId,
    );
  }

  static void clearBuffer() {
    if (_buffer.isEmpty) return;
    _buffer.clear();
    revisionNotifier.value++;
  }

  static String exportSanitizedLog() {
    if (_buffer.isEmpty) {
      return 'No diagnostic events recorded in this session.';
    }
    return _buffer.map((entry) => entry.toLine()).join('\n');
  }

  static void _record(
    DiagnosticLogLevel level,
    String tag,
    String safeMsg, {
    String? errorCode,
    String? requestId,
  }) {
    if (_buffer.length >= maxBufferedEntries) {
      _buffer.removeAt(0);
    }
    _buffer.add(
      DiagnosticLogEntry(
        timestamp: DateTime.now().toUtc(),
        level: level,
        tag: tag,
        message: safeMsg,
        errorCode: errorCode,
        requestId: requestId,
      ),
    );
    revisionNotifier.value++;
  }
}
