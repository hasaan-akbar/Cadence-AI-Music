import '../models/local_track_model.dart';
import 'local_music_platform_channel.dart';

/// Coordinates asynchronous, off-UI-thread audio metadata extraction and applies
/// safe fallbacks whenever embedded tags are missing or malformed.
class LocalMusicMetadataService {
  LocalMusicMetadataService({LocalMusicPlatformGateway? gateway})
    : _gateway = gateway ?? LocalMusicPlatformChannel();

  final LocalMusicPlatformGateway _gateway;

  /// Extracts metadata for [pickedFiles] in a single background batch and maps
  /// them into sanitized [LocalTrackModel] records.
  Future<List<LocalTrackModel>> extractTracks({
    required List<PickedAudioFile> pickedFiles,
    DateTime? importedAt,
  }) async {
    if (pickedFiles.isEmpty) return const <LocalTrackModel>[];

    final timestamp = (importedAt ?? DateTime.now()).toUtc();
    final uris = pickedFiles.map((f) => f.uri).toList(growable: false);
    final extractedList = await _gateway.extractMetadataBatch(uris);
    final byUri = <String, ExtractedAudioMetadata>{
      for (final item in extractedList) item.uri: item,
    };

    final tracks = <LocalTrackModel>[];
    for (final picked in pickedFiles) {
      final meta = byUri[picked.uri];
      final fileName =
          (meta?.fileName.trim().isNotEmpty == true
              ? meta!.fileName.trim()
              : picked.fileName.trim());
      final safeFileName = fileName.isNotEmpty ? fileName : 'Unknown Audio';

      final rawTitle = LocalAudioFormats.sanitizeMetadata(meta?.title ?? '');
      final parsedTitleAndArtist = _inferFromFileName(safeFileName);
      final title = rawTitle.isNotEmpty
          ? rawTitle
          : parsedTitleAndArtist.title;

      final rawArtist = LocalAudioFormats.sanitizeMetadata(meta?.artist ?? '');
      final artist = rawArtist.isNotEmpty
          ? rawArtist
          : (parsedTitleAndArtist.artist ?? 'Unknown Artist');

      final rawAlbum = LocalAudioFormats.sanitizeMetadata(meta?.album ?? '');
      final album = rawAlbum.isNotEmpty ? rawAlbum : null;

      final durationMs = (meta?.durationMs ?? 0) > 0 ? meta!.durationMs : 0;
      final sizeBytes = (meta?.sizeBytes ?? 0) > 0
          ? meta!.sizeBytes
          : picked.sizeBytes;
      final mimeType =
          (meta?.mimeType?.trim().isNotEmpty == true)
              ? meta!.mimeType!.trim()
              : picked.mimeType?.trim();

      tracks.add(
        LocalTrackModel(
          id: buildStableTrackId(picked.uri),
          title: title,
          artist: artist,
          album: album,
          durationMs: durationMs,
          artworkPath:
              (meta?.artworkPath?.trim().isNotEmpty == true)
                  ? meta!.artworkPath!.trim()
                  : null,
          uri: picked.uri,
          fileName: safeFileName,
          mimeType: mimeType,
          sizeBytes: sizeBytes,
          trackNumber: meta?.trackNumber,
          importedAt: timestamp,
          isAccessible: meta?.isAccessible ?? true,
        ),
      );
    }

    return tracks;
  }

  /// Builds a deterministic, collision-resistant ID for a local track URI so
  /// duplicate imports are reliably detected across sessions.
  static String buildStableTrackId(String uri) {
    // 64-bit FNV-1a style hash split into two 32-bit lanes (safe across all
    // Dart targets including web).
    var h1 = 0x811c9dc5;
    var h2 = 0x01000193;
    for (final unit in uri.codeUnits) {
      h1 ^= unit;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 ^= (unit << 1) ^ 0x5A;
      h2 = (h2 * 0x01000193) & 0xFFFFFFFF;
    }
    final hex1 = h1.toRadixString(16).padLeft(8, '0');
    final hex2 = h2.toRadixString(16).padLeft(8, '0');
    return 'local_$hex1$hex2';
  }

  /// Infers title (and optional `Artist - Title` artist) when embedded ID3/MP4
  /// tags are absent.
  static ({String title, String? artist}) _inferFromFileName(String fileName) {
    final cleaned = LocalAudioFormats.fallbackTitleFromFileName(fileName);
    final separator = cleaned.indexOf(' - ');
    if (separator > 1 && separator < cleaned.length - 4) {
      final candidateArtist = cleaned.substring(0, separator).trim();
      final candidateTitle = cleaned.substring(separator + 3).trim();
      if (candidateArtist.isNotEmpty && candidateTitle.isNotEmpty) {
        return (title: candidateTitle, artist: candidateArtist);
      }
    }
    return (title: cleaned, artist: null);
  }
}
