import 'dart:typed_data';

/// Magic-byte verification so a client cannot upload arbitrary bytes while
/// claiming an allowed MIME type. Uploaded bytes are never executed; they are
/// stored in GridFS and served only with the verified content type.
abstract final class FileSignature {
  /// Returns `true` if [bytes] begin with a signature valid for [mimeType].
  static bool matchesMimeType(Uint8List bytes, String mimeType) {
    if (bytes.length < 12) return false;
    switch (mimeType.toLowerCase()) {
      case 'image/jpeg':
        return _startsWith(bytes, const [0xFF, 0xD8, 0xFF]);
      case 'image/png':
        return _startsWith(bytes, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      case 'image/webp':
        return _startsWith(bytes, const [0x52, 0x49, 0x46, 0x46]) &&
            _at(bytes, 8, const [0x57, 0x45, 0x42, 0x50]);
      case 'audio/mpeg':
        return _startsWith(bytes, const [0x49, 0x44, 0x33]) ||
            (bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0);
      case 'audio/aac':
        return bytes[0] == 0xFF && (bytes[1] & 0xF6) == 0xF0;
      case 'audio/flac':
        return _startsWith(bytes, const [0x66, 0x4C, 0x61, 0x43]);
      case 'audio/wav':
        return _startsWith(bytes, const [0x52, 0x49, 0x46, 0x46]) &&
            _at(bytes, 8, const [0x57, 0x41, 0x56, 0x45]);
      case 'audio/ogg':
        return _startsWith(bytes, const [0x4F, 0x67, 0x67, 0x53]);
      case 'audio/mp4':
        return _at(bytes, 4, const [0x66, 0x74, 0x79, 0x70]);
      default:
        return false;
    }
  }

  /// Reduces [raw] to a safe single-segment file name: no directories, no
  /// traversal, no control characters, bounded length.
  static String sanitizeFileName(String raw, {String fallback = 'upload'}) {
    var name = raw.replaceAll('\u0000', '').trim();
    name = name.split(RegExp(r'[/\\]')).last; // drop any directory components
    name = name.replaceAll(RegExp(r'[^A-Za-z0-9._ \-()]'), '_');
    name = name.replaceAll(RegExp(r'\.{2,}'), '.');
    name = name.replaceAll(RegExp(r'^[.\s]+'), '');
    if (name.length > 120) {
      final dot = name.lastIndexOf('.');
      final ext = dot > 0 && name.length - dot <= 8 ? name.substring(dot) : '';
      name = name.substring(0, 120 - ext.length) + ext;
    }
    return name.isEmpty ? fallback : name;
  }

  static bool _startsWith(Uint8List b, List<int> sig) => _at(b, 0, sig);

  static bool _at(Uint8List b, int offset, List<int> sig) {
    if (b.length < offset + sig.length) return false;
    for (var i = 0; i < sig.length; i++) {
      if (b[offset + i] != sig[i]) return false;
    }
    return true;
  }
}
