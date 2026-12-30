import '../../../core/constants/api_constants.dart';

/// Host-scoped streaming transport security policy for Cadence AI.
///
/// Guarantees that private Cadence authentication credentials (`Authorization`,
/// `Cookie`, `Proxy-Authorization`, etc.) are ONLY sent to the exact trusted
/// Cadence backend origin (scheme + host + port) and are NEVER forwarded to
/// external streaming CDNs (e.g., `*.jamendo.com`) or across cross-origin
/// redirects.
abstract final class StreamSecurityPolicy {
  static const Set<String> _sensitiveHeaderNames = <String>{
    'authorization',
    'proxy-authorization',
    'cookie',
    'x-refresh-token',
    'x-api-key',
  };

  /// Returns `true` only when [uri] strictly matches the configured Cadence
  /// backend origin (exact scheme, case-insensitive host, and effective port).
  ///
  /// Rejects prefix-spoofed hosts such as `https://api.cadence.ai.evil.com`.
  static bool isTrustedBackendOrigin(Uri uri, {String? backendBaseUrl}) {
    final rawBase = (backendBaseUrl ?? ApiConstants.baseUrl).trim();
    if (rawBase.isEmpty) return false;
    final baseUri = Uri.tryParse(rawBase);
    if (baseUri == null || !baseUri.hasScheme || baseUri.host.trim().isEmpty) {
      return false;
    }
    if (!uri.hasScheme || uri.host.trim().isEmpty) return false;

    return uri.scheme.toLowerCase() == baseUri.scheme.toLowerCase() &&
        uri.host.toLowerCase() == baseUri.host.toLowerCase() &&
        _effectivePort(uri) == _effectivePort(baseUri);
  }

  /// Returns `true` only when [uri] is an HTTPS URL hosted on an official
  /// Jamendo domain (`jamendo.com` or `*.jamendo.com`).
  static bool isValidJamendoStreamUri(Uri uri) {
    if (!uri.hasScheme || uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.trim().toLowerCase();
    if (host.isEmpty) return false;
    return host == 'jamendo.com' || host.endsWith('.jamendo.com');
  }

  /// Returns `true` when [uri] is a valid Audius playback URI: either our
  /// trusted Cadence backend stream resolver endpoint OR an HTTPS external
  /// Audius content node URL resolved on demand.
  static bool isValidAudiusStreamUri(Uri uri, {String? backendBaseUrl}) {
    if (isTrustedBackendOrigin(uri, backendBaseUrl: backendBaseUrl)) {
      return true;
    }
    if (!uri.hasScheme || uri.scheme.toLowerCase() != 'https') return false;
    final host = uri.host.trim().toLowerCase();
    if (host.isEmpty ||
        host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '::1' ||
        host == '0.0.0.0') {
      return false;
    }
    return true;
  }

  /// Validates [uri] before passing it to the audio engine.
  ///
  /// Throws [FormatException] for insecure or unexpected stream URLs.
  static void validateStreamUri(
    Uri uri, {
    required bool isLocal,
    required bool isJamendo,
    bool isAudius = false,
    bool? enforceHttps,
    String? backendBaseUrl,
  }) {
    final scheme = uri.scheme.toLowerCase();
    if (isLocal || scheme == 'file' || scheme == 'content') {
      if (scheme != 'file' && scheme != 'content') {
        throw const FormatException('Invalid local audio URI scheme.');
      }
      return;
    }

    if (isJamendo) {
      if (!isValidJamendoStreamUri(uri)) {
        throw const FormatException(
          'Online Jamendo stream URL must use HTTPS on an official jamendo.com host.',
        );
      }
      return;
    }

    if (isAudius) {
      if (!isValidAudiusStreamUri(uri, backendBaseUrl: backendBaseUrl)) {
        throw const FormatException(
          'Online Audius stream URL must use the trusted Cadence backend or a secure HTTPS content node.',
        );
      }
      return;
    }

    if (scheme != 'https' && scheme != 'http') {
      throw const FormatException('Unsupported audio stream URL scheme.');
    }
    if (uri.host.trim().isEmpty) {
      throw const FormatException('Audio stream URL is missing a valid host.');
    }
    final requireHttps = enforceHttps ?? ApiConstants.enforceHttps;
    if (requireHttps && scheme != 'https') {
      throw const FormatException(
        'Secure HTTPS streaming is required in production.',
      );
    }
  }

  /// Filters [headers] for a request targeting [uri], stripping all private
  /// authentication headers unless [uri] strictly matches the trusted Cadence
  /// backend origin.
  static Map<String, String>? filterHeadersForUri(
    Uri uri,
    Map<String, String>? headers, {
    String? backendBaseUrl,
  }) {
    if (headers == null || headers.isEmpty) return null;
    final trusted = isTrustedBackendOrigin(uri, backendBaseUrl: backendBaseUrl);
    if (trusted) {
      return Map<String, String>.unmodifiable(headers);
    }
    final sanitized = <String, String>{};
    headers.forEach((key, value) {
      if (!_sensitiveHeaderNames.contains(key.trim().toLowerCase())) {
        sanitized[key] = value;
      }
    });
    return sanitized.isEmpty ? null : Map<String, String>.unmodifiable(sanitized);
  }

  /// Returns `true` only when redirecting from [from] to [to] stays on the
  /// exact same trusted Cadence backend origin (preventing cross-origin
  /// credential leakage during HTTP redirects).
  static bool shouldPreserveAuthOnRedirect(
    Uri from,
    Uri to, {
    String? backendBaseUrl,
  }) {
    if (!isTrustedBackendOrigin(from, backendBaseUrl: backendBaseUrl)) {
      return false;
    }
    return isTrustedBackendOrigin(to, backendBaseUrl: backendBaseUrl) &&
        from.scheme.toLowerCase() == to.scheme.toLowerCase() &&
        from.host.toLowerCase() == to.host.toLowerCase() &&
        _effectivePort(from) == _effectivePort(to);
  }

  static int _effectivePort(Uri uri) {
    if (uri.hasPort) return uri.port;
    return uri.scheme.toLowerCase() == 'https' ? 443 : 80;
  }
}
