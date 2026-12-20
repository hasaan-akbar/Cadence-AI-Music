import 'dart:io';

/// Server-Side Request Forgery (SSRF) defenses for any URL that the backend is
/// asked to fetch or that is read from configuration.
abstract final class UrlSafety {
  /// Hostnames that expose cloud metadata or loopback services.
  static const Set<String> _blockedHostnames = <String>{
    'localhost',
    'metadata.google.internal',
    'metadata',
    'instance-data',
  };

  /// Returns `null` when [raw] is acceptable, otherwise a short reason.
  ///
  /// Rules:
  /// - absolute `https` URL (or `http` when [allowHttp]),
  /// - no embedded credentials,
  /// - host is not loopback / link-local / private / metadata
  ///   (unless [allowPrivateNetwork], for operator-run internal services).
  static String? validateOutboundUrl(
    String raw, {
    bool allowHttp = false,
    bool allowPrivateNetwork = false,
  }) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !uri.isAbsolute || uri.host.isEmpty) {
      return 'URL is not a valid absolute URL.';
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && !(allowHttp && scheme == 'http')) {
      return 'URL must use HTTPS.';
    }
    if (uri.userInfo.isNotEmpty) {
      return 'URL must not contain embedded credentials.';
    }
    final host = uri.host.toLowerCase();
    if (_blockedHostnames.contains(host) || host.endsWith('.internal')) {
      return 'URL host is not allowed.';
    }
    final address = InternetAddress.tryParse(host);
    if (address != null) {
      if (_isMetadataOrLinkLocal(address)) {
        return 'URL host is not allowed.';
      }
      if (!allowPrivateNetwork && _isPrivateOrLoopback(address)) {
        return 'URL host is not allowed.';
      }
    } else if (!allowPrivateNetwork && host.endsWith('.local')) {
      return 'URL host is not allowed.';
    }
    return null;
  }

  static bool _isMetadataOrLinkLocal(InternetAddress a) {
    if (a.isLinkLocal) return true;
    if (a.type == InternetAddressType.IPv4) {
      final b = a.rawAddress;
      return b[0] == 169 && b[1] == 254;
    }
    return false;
  }

  static bool _isPrivateOrLoopback(InternetAddress a) {
    if (a.isLoopback || a.isMulticast) return true;
    final b = a.rawAddress;
    if (a.type == InternetAddressType.IPv4) {
      if (b[0] == 10 || b[0] == 0) return true;
      if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return true;
      if (b[0] == 192 && b[1] == 168) return true;
      if (b[0] == 100 && b[1] >= 64 && b[1] <= 127) return true; // CGNAT
    } else if (b.isNotEmpty && (b[0] & 0xFE) == 0xFC) {
      return true; // IPv6 unique local fc00::/7
    }
    return false;
  }
}
