import '../../../shared/enums/audio_source_type.dart';
import '../../music_player/models/track_model.dart';
import '../../playlists/models/playlist_model.dart';

/// Sort orders supported by the Cadence AI Local Music Library.
enum LocalMusicSortOption {
  title('title', 'Title (A–Z)'),
  recentlyAdded('recently_added', 'Recently Added'),
  artist('artist', 'Artist (A–Z)'),
  album('album', 'Album (A–Z)');

  const LocalMusicSortOption(this.id, this.label);

  final String id;
  final String label;

  /// Resolves a persisted sort ID safely, defaulting to [title] (A–Z) for
  /// backward compatibility with snapshots saved before Stage 2.
  static LocalMusicSortOption fromId(String? raw) {
    final cleaned = raw?.trim().toLowerCase();
    for (final option in LocalMusicSortOption.values) {
      if (option.id == cleaned) return option;
    }
    return LocalMusicSortOption.title;
  }
}

/// Top-level browsing categories in the Local Music Library.
enum LocalLibraryCategory {
  allSongs('All Songs'),
  favorites('Favorites'),
  recentlyPlayed('Recently Played'),
  albums('Albums'),
  artists('Artists'),
  folders('Folders'),
  recentlyAdded('Recently Added');

  const LocalLibraryCategory(this.label);

  final String label;
}

/// Supported audio file extensions and MIME types for local import.
abstract final class LocalAudioFormats {
  static const Set<String> supportedExtensions = <String>{
    'mp3',
    'm4a',
    'm4b',
    'aac',
    'wav',
    'flac',
    'ogg',
    'oga',
    'opus',
    'amr',
    '3gp',
    '3gpp',
    'wma',
    'aiff',
    'aif',
    'webm',
    'mp4a',
  };

  static const Set<String> supportedMimeTypes = <String>{
    'audio/mpeg',
    'audio/mp3',
    'audio/mp4',
    'audio/mp4a-latm',
    'audio/x-m4a',
    'audio/m4a',
    'audio/aac',
    'audio/aacp',
    'audio/x-aac',
    'audio/wav',
    'audio/x-wav',
    'audio/wave',
    'audio/vnd.wave',
    'audio/flac',
    'audio/x-flac',
    'audio/ogg',
    'application/ogg',
    'audio/opus',
    'audio/amr',
    'audio/amr-wb',
    'audio/3gpp',
    'audio/3gp',
    'audio/webm',
    'audio/x-ms-wma',
    'audio/aiff',
    'audio/x-aiff',
  };

  /// Returns the normalized lowercase extension without leading dot, or empty.
  static String extractExtension(String nameOrUri) {
    final cleaned = nameOrUri.split('?').first.split('#').first.trim();
    final dotIndex = cleaned.lastIndexOf('.');
    if (dotIndex < 0 || dotIndex >= cleaned.length - 1) return '';
    return cleaned.substring(dotIndex + 1).trim().toLowerCase();
  }

  /// Validates whether a file is a supported local audio format by extension
  /// or MIME type.
  static bool isSupported({required String fileName, String? mimeType}) {
    final ext = extractExtension(fileName);
    if (ext.isNotEmpty && supportedExtensions.contains(ext)) {
      return true;
    }
    final normalizedMime = mimeType?.trim().toLowerCase().split(';').first;
    if (normalizedMime != null && supportedMimeTypes.contains(normalizedMime)) {
      return true;
    }
    return false;
  }

  static const int maxLocalAudioSizeBytes = 500 * 1024 * 1024; // 500 MiB

  /// Validates that [rawUri] is a safe local device reference (`content://`,
  /// `file://`, or local filesystem path) without path traversal, NUL bytes,
  /// or remote/executable URI schemes.
  static bool isSafeLocalUri(String rawUri) {
    final trimmed = rawUri.trim();
    if (trimmed.isEmpty || trimmed.length > 2048) return false;
    if (trimmed.contains('\u0000') ||
        RegExp(r'[\u0001-\u001F\u007F]').hasMatch(trimmed)) {
      return false;
    }
    final decoded = _tryDecodeUri(trimmed);
    if (decoded.contains('\u0000')) return false;
    if (RegExp(r'(^|[/\\])\.\.([/\\]|$)').hasMatch(trimmed) ||
        RegExp(r'(^|[/\\])\.\.([/\\]|$)').hasMatch(decoded)) {
      return false;
    }

    final schemeMatch = RegExp(r'^([A-Za-z][A-Za-z0-9+.-]*):').firstMatch(trimmed);
    if (schemeMatch != null) {
      final scheme = schemeMatch.group(1)!.toLowerCase();
      // Single-letter Windows drive prefix (e.g. C:\Music\track.mp3).
      if (scheme.length == 1) return true;
      if (scheme != 'content' && scheme != 'file') {
        return false;
      }
    }
    return true;
  }

  static String _tryDecodeUri(String raw) {
    try {
      return Uri.decodeFull(raw);
    } catch (_) {
      return raw;
    }
  }

  /// Strips control and bidirectional-override characters from imported local
  /// track metadata before storing or rendering it.
  static String sanitizeMetadata(String raw, {int maxLength = 160}) {
    final cleaned = raw
        .replaceAll(RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]'), '')
        .replaceAll(RegExp(r'[\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]'), '')
        .trim();
    return cleaned.length > maxLength ? cleaned.substring(0, maxLength) : cleaned;
  }

  /// Extracts a human-readable fallback track title from a filename.
  static String fallbackTitleFromFileName(String fileName) {
    final base = sanitizeMetadata(
      fileName
          .trim()
          .split(RegExp(r'[/\\]'))
          .last
          .replaceFirst(RegExp(r'\.[A-Za-z0-9]{2,5}$'), '')
          .replaceAll(RegExp(r'[_]+'), ' ')
          .replaceAll(RegExp(r'\s+'), ' '),
    );
    return base.isNotEmpty ? base : 'Unknown Track';
  }
}

/// On-device persisted metadata and file/URI reference for an imported local
/// audio track. Audio binaries are NEVER uploaded to MongoDB Atlas or any
/// remote server.
class LocalTrackModel {
  const LocalTrackModel({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    this.durationMs = 0,
    this.artworkPath,
    required this.uri,
    required this.fileName,
    this.mimeType,
    this.sizeBytes = 0,
    this.trackNumber,
    required this.importedAt,
    this.sourceType = AudioSourceType.local,
    this.isAccessible = true,
    this.mediaStoreId,
    this.albumId,
    this.relativePath,
  });

  final String id;
  final String title;
  final String artist;
  final String? album;
  final int durationMs;

  /// Optional path to an app-private cached album artwork thumbnail extracted
  /// from embedded ID3/MP4/Vorbis tags.
  final String? artworkPath;

  /// Persistable Android SAF or MediaStore `content://` URI or local filesystem path.
  final String uri;
  final String fileName;
  final String? mimeType;
  final int sizeBytes;
  final int? trackNumber;
  final DateTime importedAt;
  final AudioSourceType sourceType;

  /// Runtime accessibility flag indicating whether the source file/URI can
  /// currently be opened for playback.
  final bool isAccessible;

  /// Stable Android MediaStore `_ID` when discovered via MediaStore scanning.
  final int? mediaStoreId;

  /// Stable Android MediaStore `ALBUM_ID` used for album-level artwork caching.
  final int? albumId;

  /// Relative storage folder reported by MediaStore (e.g. `Music/`, `Download/`).
  final String? relativePath;

  int get durationSeconds =>
      durationMs > 0 ? (durationMs / 1000.0).round() : 0;

  Duration get duration => Duration(milliseconds: durationMs > 0 ? durationMs : 0);

  String get formatBadge {
    final ext = LocalAudioFormats.extractExtension(fileName);
    if (ext.isNotEmpty) return ext.toUpperCase();
    final mime = mimeType?.toLowerCase() ?? '';
    if (mime.contains('flac')) return 'FLAC';
    if (mime.contains('wav')) return 'WAV';
    if (mime.contains('opus')) return 'OPUS';
    if (mime.contains('ogg')) return 'OGG';
    if (mime.contains('aac')) return 'AAC';
    if (mime.contains('mp4') || mime.contains('m4a')) return 'M4A';
    if (mime.contains('mpeg') || mime.contains('mp3')) return 'MP3';
    return 'LOCAL';
  }

  String get formattedDuration {
    final totalSeconds = durationSeconds;
    if (totalSeconds <= 0) return '--:--';
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  LocalTrackModel copyWith({
    String? title,
    String? artist,
    String? album,
    int? durationMs,
    String? artworkPath,
    bool? isAccessible,
    int? trackNumber,
    int? mediaStoreId,
    int? albumId,
    String? relativePath,
    int? sizeBytes,
    String? mimeType,
  }) {
    return LocalTrackModel(
      id: id,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      durationMs: durationMs ?? this.durationMs,
      artworkPath: artworkPath ?? this.artworkPath,
      uri: uri,
      fileName: fileName,
      mimeType: mimeType ?? this.mimeType,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      trackNumber: trackNumber ?? this.trackNumber,
      importedAt: importedAt,
      sourceType: sourceType,
      isAccessible: isAccessible ?? this.isAccessible,
      mediaStoreId: mediaStoreId ?? this.mediaStoreId,
      albumId: albumId ?? this.albumId,
      relativePath: relativePath ?? this.relativePath,
    );
  }

  /// Converts this local track into the shared [TrackModel] consumed by
  /// `PlayerProvider`, `QueueProvider`, `MiniPlayer`, and `FullPlayerScreen`.
  TrackModel toTrackModel() {
    return TrackModel(
      id: id,
      title: title,
      artistId: '',
      artistName: artist.trim().isNotEmpty ? artist.trim() : 'Unknown Artist',
      albumId: albumId != null && albumId! > 0 ? 'local_album_$albumId' : null,
      albumTitle: (album != null && album!.trim().isNotEmpty)
          ? album!.trim()
          : 'Local Device',
      audioUrl: uri,
      artworkUrl: artworkPath,
      durationSeconds: durationSeconds,
      sourceType: AudioSourceType.local,
      trackNumber: trackNumber,
      importedAt: importedAt,
    );
  }

  /// Converts this local track into a [PlaylistTrackItem] so playlists can
  /// display and play local tracks seamlessly alongside online tracks.
  PlaylistTrackItem toPlaylistTrackItem() {
    return PlaylistTrackItem(
      id: id,
      title: title,
      artistId: '',
      artistName: artist.trim().isNotEmpty ? artist.trim() : 'Unknown Artist',
      albumId: null,
      albumTitle: album,
      audioUrl: uri,
      artworkUrl: artworkPath,
      durationSeconds: durationSeconds,
      language: 'en',
      isLiked: false,
      isAiSynthesized: false,
      sourceType: AudioSourceType.local,
    );
  }

  factory LocalTrackModel.fromMap(Map<String, dynamic> map) {
    final rawImported = map['importedAt'];
    final importedAt = rawImported is String
        ? (DateTime.tryParse(rawImported)?.toUtc() ?? DateTime.now().toUtc())
        : DateTime.now().toUtc();
    final fileName = (map['fileName'] as String?)?.trim() ?? 'Unknown Audio';
    final rawTitle = (map['title'] as String?)?.trim() ?? '';
    final rawArtist = (map['artist'] as String?)?.trim() ?? '';
    final rawAlbum = (map['album'] as String?)?.trim();

    return LocalTrackModel(
      id: (map['id'] as String?)?.trim() ?? '',
      title: rawTitle.isNotEmpty
          ? rawTitle
          : LocalAudioFormats.fallbackTitleFromFileName(fileName),
      artist: rawArtist.isNotEmpty ? rawArtist : 'Unknown Artist',
      album: (rawAlbum != null && rawAlbum.isNotEmpty) ? rawAlbum : null,
      durationMs: ((map['durationMs'] as num?)?.toInt() ?? 0).clamp(
        0,
        86400000,
      ),
      artworkPath: (map['artworkPath'] as String?)?.trim().isNotEmpty == true
          ? (map['artworkPath'] as String).trim()
          : null,
      uri: (map['uri'] as String?)?.trim() ?? '',
      fileName: fileName,
      mimeType: (map['mimeType'] as String?)?.trim(),
      sizeBytes: ((map['sizeBytes'] as num?)?.toInt() ?? 0).clamp(
        0,
        10737418240,
      ),
      trackNumber: (map['trackNumber'] as num?)?.toInt(),
      importedAt: importedAt,
      sourceType: AudioSourceType.local,
      isAccessible: (map['isAccessible'] as bool?) ?? true,
      mediaStoreId: (map['mediaStoreId'] as num?)?.toInt(),
      albumId: (map['albumId'] as num?)?.toInt(),
      relativePath: (map['relativePath'] as String?)?.trim(),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'artist': artist,
      if (album != null) 'album': album,
      'durationMs': durationMs,
      if (artworkPath != null) 'artworkPath': artworkPath,
      'uri': uri,
      'fileName': fileName,
      if (mimeType != null) 'mimeType': mimeType,
      'sizeBytes': sizeBytes,
      if (trackNumber != null) 'trackNumber': trackNumber,
      'importedAt': importedAt.toUtc().toIso8601String(),
      'sourceType': AudioSourceType.local.code,
      if (mediaStoreId != null) 'mediaStoreId': mediaStoreId,
      if (albumId != null && albumId! > 0) 'albumId': albumId,
      if (relativePath != null && relativePath!.isNotEmpty)
        'relativePath': relativePath,
    };
  }
}

/// On-device local playlist definition for users who want offline/local-only
/// playlists without uploading anything to MongoDB Atlas.
class LocalPlaylistRecord {
  const LocalPlaylistRecord({
    required this.id,
    required this.name,
    this.description,
    this.trackIds = const <String>[],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String? description;
  final List<String> trackIds;
  final DateTime createdAt;
  final DateTime updatedAt;

  LocalPlaylistRecord copyWith({
    String? name,
    String? description,
    List<String>? trackIds,
    DateTime? updatedAt,
  }) {
    return LocalPlaylistRecord(
      id: id,
      name: name ?? this.name,
      description: description ?? this.description,
      trackIds: trackIds ?? this.trackIds,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  PlaylistModel toPlaylistModel({int totalDurationSeconds = 0}) {
    return PlaylistModel(
      id: id,
      title: name,
      ownerId: 'local_device',
      description: description ?? 'On-device playlist',
      trackIds: trackIds,
      trackCount: trackIds.length,
      totalDurationSeconds: totalDurationSeconds,
      isPublic: false,
      visibility: 'private',
      isAiGenerated: false,
      isOwned: true,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  factory LocalPlaylistRecord.fromMap(Map<String, dynamic> map) {
    final rawIds = map['trackIds'];
    final now = DateTime.now().toUtc();
    return LocalPlaylistRecord(
      id: (map['id'] as String?)?.trim() ?? '',
      name: (map['name'] as String?)?.trim() ?? 'Local Playlist',
      description: (map['description'] as String?)?.trim(),
      trackIds: rawIds is List
          ? rawIds.whereType<String>().where((e) => e.isNotEmpty).toList()
          : const <String>[],
      createdAt: map['createdAt'] is String
          ? (DateTime.tryParse(map['createdAt'] as String)?.toUtc() ?? now)
          : now,
      updatedAt: map['updatedAt'] is String
          ? (DateTime.tryParse(map['updatedAt'] as String)?.toUtc() ?? now)
          : now,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      if (description != null) 'description': description,
      'trackIds': trackIds,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }
}

/// Live progress snapshot emitted while scanning the Android MediaStore audio
/// library.
class LocalScanProgress {
  const LocalScanProgress({
    this.totalDiscovered = 0,
    this.processedCount = 0,
    this.importedCount = 0,
    this.skippedCount = 0,
    this.failedCount = 0,
    this.isComplete = false,
    this.phaseMessage = 'Scanning device audio...',
  });

  final int totalDiscovered;
  final int processedCount;
  final int importedCount;
  final int skippedCount;
  final int failedCount;
  final bool isComplete;
  final String phaseMessage;

  double? get fraction => totalDiscovered > 0
      ? (processedCount / totalDiscovered).clamp(0.0, 1.0)
      : null;

  LocalScanProgress copyWith({
    int? totalDiscovered,
    int? processedCount,
    int? importedCount,
    int? skippedCount,
    int? failedCount,
    bool? isComplete,
    String? phaseMessage,
  }) {
    return LocalScanProgress(
      totalDiscovered: totalDiscovered ?? this.totalDiscovered,
      processedCount: processedCount ?? this.processedCount,
      importedCount: importedCount ?? this.importedCount,
      skippedCount: skippedCount ?? this.skippedCount,
      failedCount: failedCount ?? this.failedCount,
      isComplete: isComplete ?? this.isComplete,
      phaseMessage: phaseMessage ?? this.phaseMessage,
    );
  }
}

/// Summary returned by an automatic scan or manual import operation.
class LocalImportResult {
  const LocalImportResult({
    this.cancelled = false,
    this.totalDiscovered = 0,
    this.importedTracks = const <LocalTrackModel>[],
    this.duplicateCount = 0,
    this.updatedCount = 0,
    this.unsupportedFiles = const <String>[],
    this.inaccessibleFiles = const <String>[],
    this.failedCount = 0,
    this.permissionDenied = false,
    this.permissionPermanentlyDenied = false,
    this.errorMessage,
  });

  final bool cancelled;
  final int totalDiscovered;
  final List<LocalTrackModel> importedTracks;
  final int duplicateCount;
  final int updatedCount;
  final List<String> unsupportedFiles;
  final List<String> inaccessibleFiles;
  final int failedCount;
  final bool permissionDenied;
  final bool permissionPermanentlyDenied;
  final String? errorMessage;

  int get importedCount => importedTracks.length;
  int get skippedCount => unsupportedFiles.length + inaccessibleFiles.length;
  bool get hasErrors =>
      (errorMessage != null && errorMessage!.isNotEmpty) || permissionDenied;

  String buildSummaryMessage() {
    if (errorMessage != null && errorMessage!.isNotEmpty) {
      return errorMessage!;
    }
    if (permissionPermanentlyDenied) {
      return 'Audio permission is permanently denied. Open Settings to allow access to your device music.';
    }
    if (permissionDenied) {
      return 'Audio permission is required to scan and import songs from your device.';
    }
    if (cancelled) {
      return 'Import cancelled.';
    }
    final parts = <String>[];
    if (totalDiscovered > 0) {
      parts.add('$totalDiscovered discovered');
    }
    if (importedCount > 0) {
      parts.add(
        importedCount == 1
            ? 'Imported 1 song'
            : 'Imported $importedCount songs',
      );
    }
    if (duplicateCount > 0) {
      parts.add(
        duplicateCount == 1
            ? '1 already imported'
            : '$duplicateCount already imported',
      );
    }
    if (unsupportedFiles.isNotEmpty) {
      parts.add(
        unsupportedFiles.length == 1
            ? '1 unsupported skipped'
            : '${unsupportedFiles.length} unsupported skipped',
      );
    }
    if (inaccessibleFiles.isNotEmpty) {
      parts.add(
        inaccessibleFiles.length == 1
            ? '1 unreadable skipped'
            : '${inaccessibleFiles.length} unreadable skipped',
      );
    }
    if (failedCount > 0) {
      parts.add(
        failedCount == 1 ? '1 failed' : '$failedCount failed',
      );
    }
    if (parts.isEmpty) {
      return 'No accessible audio files were found on this device.';
    }
    return '${parts.join(' • ')}.';
  }
}

/// Immutable grouped local album built from on-device [LocalTrackModel]s.
class LocalAlbumGroup {
  const LocalAlbumGroup({
    required this.id,
    required this.title,
    required this.artistDisplay,
    this.albumId,
    this.artworkPath,
    required this.tracks,
  });

  final String id;
  final String title;
  final String artistDisplay;
  final int? albumId;
  final String? artworkPath;
  final List<LocalTrackModel> tracks;

  int get trackCount => tracks.length;
  Duration get totalDuration => Duration(
    milliseconds: tracks.fold<int>(0, (acc, t) => acc + t.durationMs),
  );
}

/// Immutable grouped local artist built from normalized artist names.
class LocalArtistGroup {
  const LocalArtistGroup({
    required this.id,
    required this.name,
    this.artworkPath,
    required this.tracks,
    required this.albumCount,
  });

  final String id;
  final String name;
  final String? artworkPath;
  final List<LocalTrackModel> tracks;
  final int albumCount;

  int get trackCount => tracks.length;
}

/// Immutable grouped device folder built from MediaStore `relativePath`.
class LocalFolderGroup {
  const LocalFolderGroup({
    required this.id,
    required this.name,
    required this.fullPath,
    this.artworkPath,
    required this.tracks,
  });

  final String id;
  final String name;
  final String fullPath;
  final String? artworkPath;
  final List<LocalTrackModel> tracks;

  int get trackCount => tracks.length;
}

/// Immutable on-device playback history entry for a local audio track.
class LocalRecentlyPlayedEntry {
  const LocalRecentlyPlayedEntry({
    required this.trackId,
    required this.playedAt,
  });

  final String trackId;
  final DateTime playedAt;

  factory LocalRecentlyPlayedEntry.fromMap(Map<String, dynamic> map) {
    final rawTime = map['playedAt'];
    final parsed = rawTime is String
        ? (DateTime.tryParse(rawTime)?.toUtc() ?? DateTime.now().toUtc())
        : DateTime.now().toUtc();
    return LocalRecentlyPlayedEntry(
      trackId: (map['trackId'] as String?)?.trim() ?? '',
      playedAt: parsed,
    );
  }

  Map<String, Object?> toMap() => <String, Object?>{
    'trackId': trackId,
    'playedAt': playedAt.toUtc().toIso8601String(),
  };
}
