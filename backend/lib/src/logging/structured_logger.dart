import 'dart:convert';

/// Structured, secret-redacting single-line JSON logger for production
/// observability on container platforms (Render, Railway, Cloud Run, Fly.io).
///
/// Automatically redacts passwords, JWTs, Bearer tokens, API keys, cookies,
/// and MongoDB connection strings before serializing.
class StructuredLogger {
  const StructuredLogger({this.sink});

  final void Function(String line)? sink;

  static const Set<String> _sensitiveKeyFragments = <String>{
    'password',
    'passwd',
    'secret',
    'token',
    'authorization',
    'cookie',
    'apikey',
    'api_key',
    'client_id',
    'mongodb_uri',
    'mongodburi',
    'connectionuri',
    'jwt',
  };

  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9\-._~+/]+=*',
    caseSensitive: false,
  );
  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}',
  );
  static final RegExp _mongoUriPattern = RegExp(
    r'mongodb(?:\+srv)?://[^\s"]+',
    caseSensitive: false,
  );
  static final RegExp _querySecretPattern = RegExp(
    r'([?&](?:client_id|token|api_key|key|secret|password)=)[^&\s"]+',
    caseSensitive: false,
  );

  void info(
    String event, {
    String? requestId,
    Map<String, Object?> fields = const <String, Object?>{},
  }) => _emit('info', event, requestId: requestId, fields: fields);

  void warn(
    String event, {
    String? requestId,
    Map<String, Object?> fields = const <String, Object?>{},
  }) => _emit('warn', event, requestId: requestId, fields: fields);

  void error(
    String event, {
    String? requestId,
    Map<String, Object?> fields = const <String, Object?>{},
  }) => _emit('error', event, requestId: requestId, fields: fields);

  void _emit(
    String level,
    String event, {
    String? requestId,
    Map<String, Object?> fields = const <String, Object?>{},
  }) {
    final record = <String, Object?>{
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      'level': level,
      'event': event,
      if (requestId != null && requestId.isNotEmpty) 'requestId': requestId,
      ...sanitizeMap(fields),
    };
    final line = jsonEncode(record);
    final target = sink;
    if (target != null) {
      target(line);
    } else {
      // ignore: avoid_print
      print(line);
    }
  }

  /// Recursively redacts sensitive keys and secret patterns in [input].
  static Map<String, Object?> sanitizeMap(Map<String, Object?> input) {
    final out = <String, Object?>{};
    input.forEach((key, value) {
      if (_isSensitiveKey(key)) {
        out[key] = '[REDACTED]';
      } else {
        out[key] = _sanitizeValue(value);
      }
    });
    return out;
  }

  static Object? _sanitizeValue(Object? value) {
    if (value == null || value is num || value is bool) return value;
    if (value is String) return sanitizeString(value);
    if (value is Map) {
      final map = <String, Object?>{};
      for (final entry in value.entries) {
        final k = entry.key.toString();
        map[k] = _isSensitiveKey(k)
            ? '[REDACTED]'
            : _sanitizeValue(entry.value);
      }
      return map;
    }
    if (value is Iterable) {
      return value.map(_sanitizeValue).toList(growable: false);
    }
    return sanitizeString(value.toString());
  }

  static bool _isSensitiveKey(String key) {
    final lower = key.trim().toLowerCase().replaceAll('-', '_');
    return _sensitiveKeyFragments.any(lower.contains);
  }

  /// Redacts Bearer tokens, JWTs, MongoDB URIs, and secret query parameters.
  static String sanitizeString(String raw) {
    var safe = raw.replaceAll(_bearerPattern, 'Bearer [REDACTED]');
    safe = safe.replaceAll(_jwtPattern, '[REDACTED_JWT]');
    safe = safe.replaceAll(_mongoUriPattern, 'mongodb://[REDACTED]');
    safe = safe.replaceAllMapped(
      _querySecretPattern,
      (m) => '${m.group(1)}[REDACTED]',
    );
    return safe;
  }
}
