import '../shared/exceptions/api_exception.dart';

/// Reusable, dependency-free input validation primitives that defend the
/// MongoDB data layer against operator injection, query manipulation, and
/// parser-abuse payloads.
///
/// Defense in depth: services still bind values as typed `String`s in
/// `where.eq(...)` selectors; these guards reject hostile structure *before*
/// any handler or repository sees it.
abstract final class InputGuard {
  static const int maxJsonDepth = 12;
  static const int maxJsonKeyLength = 128;
  static const int maxQueryParameters = 40;
  static const int maxQueryStringLength = 2048;
  static const int maxPathSegmentLength = 160;

  /// Application-generated identifiers (`med_…`, `pl_…`, `ses_…`, UUID-ish).
  static final RegExp _safeIdentifier = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_\-:.]{0,127}$');
  static final RegExp _objectIdHex = RegExp(r'^[0-9a-fA-F]{24}$');

  /// Returns `true` if [key] could be interpreted by MongoDB as an operator
  /// (`$where`, `$ne`, …), contains a NUL byte, or is abnormally long.
  static bool isDangerousKey(String key) {
    return key.startsWith(r'$') ||
        key.contains('\u0000') ||
        key.length > maxJsonKeyLength;
  }

  /// Recursively rejects operator keys, NUL characters, and excessive nesting
  /// in untrusted decoded JSON. Throws [BadRequestException] (400).
  static void assertSafeJson(Object? value, {int depth = 0}) {
    if (depth > maxJsonDepth) {
      throw const BadRequestException(
        'Request body is nested too deeply.',
        code: 'payload_too_deep',
      );
    }
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key;
        if (key is! String || isDangerousKey(key)) {
          throw const BadRequestException(
            'Request contains disallowed field names.',
            code: 'forbidden_field',
          );
        }
        assertSafeJson(entry.value, depth: depth + 1);
      }
    } else if (value is List) {
      for (final element in value) {
        assertSafeJson(element, depth: depth + 1);
      }
    } else if (value is String && value.contains('\u0000')) {
      throw const BadRequestException(
        'Request contains invalid characters.',
        code: 'invalid_characters',
      );
    }
  }

  /// Rejects bracket / operator syntax in query-string keys such as
  /// `?email[$ne]=x` or `?filter[$regex]=.*` and oversized query strings.
  static void assertSafeQuery(Uri uri) {
    if (uri.query.length > maxQueryStringLength) {
      throw const BadRequestException(
        'Query string is too long.',
        code: 'query_too_long',
      );
    }
    final params = uri.queryParametersAll;
    if (params.length > maxQueryParameters) {
      throw const BadRequestException(
        'Too many query parameters.',
        code: 'too_many_parameters',
      );
    }
    for (final key in params.keys) {
      if (key.contains(r'$') ||
          key.contains('[') ||
          key.contains(']') ||
          key.contains('\u0000')) {
        throw const BadRequestException(
          'Query parameters contain disallowed syntax.',
          code: 'forbidden_query_parameter',
        );
      }
    }
  }

  /// Rejects path segments carrying operator syntax, traversal, or NULs.
  static void assertSafePath(List<String> segments) {
    for (final segment in segments) {
      if (segment.length > maxPathSegmentLength ||
          segment.contains(r'$') ||
          segment.contains('\u0000') ||
          segment == '..' ||
          segment.contains('/') ||
          segment.contains(r'\')) {
        throw const BadRequestException(
          'Request path contains invalid characters.',
          code: 'invalid_path',
        );
      }
    }
  }

  /// Validates an application identifier before it is used in a lookup.
  static String requireIdentifier(String? value, {String name = 'id'}) {
    final trimmed = value?.trim() ?? '';
    if (!_safeIdentifier.hasMatch(trimmed)) {
      throw BadRequestException('$name is invalid.', code: 'invalid_identifier');
    }
    return trimmed;
  }

  static bool isSafeIdentifier(String? value) =>
      value != null && _safeIdentifier.hasMatch(value);

  /// Validates a 24-char hex MongoDB ObjectId before `ObjectId.fromHexString`.
  static bool isObjectIdHex(String? value) =>
      value != null && _objectIdHex.hasMatch(value);

  /// Returns [value] only when it is present in [allowed]; otherwise [fallback].
  /// Use for allowlisted sort / filter / search fields.
  static String allowlisted(
    String? value,
    Set<String> allowed, {
    required String fallback,
  }) {
    final normalized = value?.trim().toLowerCase();
    if (normalized == null || !allowed.contains(normalized)) return fallback;
    return normalized;
  }

  /// Escapes [raw] for safe literal use inside a MongoDB `$regex` pattern and
  /// caps its length so user text can never alter pattern semantics or cause
  /// catastrophic backtracking.
  static String escapeRegexLiteral(String raw, {int maxLength = 100}) {
    final bounded = raw.length > maxLength ? raw.substring(0, maxLength) : raw;
    return bounded.replaceAllMapped(
      RegExp(r'[.*+?^${}()|[\]\\\-/]'),
      (m) => '\\${m[0]}',
    );
  }

  /// Strips control and bidirectional-override characters from untrusted text
  /// destined for storage or display and enforces [maxLength].
  static String sanitizeText(String raw, {int maxLength = 500}) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'), '')
        .replaceAll(RegExp(r'[\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]'), '')
        .trim();
    return cleaned.length > maxLength ? cleaned.substring(0, maxLength) : cleaned;
  }
}
