import '../../../shared/enums/music_language.dart';
import '../../music_player/models/track_model.dart';

/// Lifecycle states for an offline audio download task (SRS FR-DL-02).
enum DownloadStatus {
  queued(apiValue: 'queued', label: 'Queued'),
  downloading(apiValue: 'downloading', label: 'Downloading'),
  completed(apiValue: 'completed', label: 'Downloaded'),
  failed(apiValue: 'failed', label: 'Failed'),
  cancelled(apiValue: 'cancelled', label: 'Cancelled');

  const DownloadStatus({required this.apiValue, required this.label});

  final String apiValue;
  final String label;

  bool get isActive =>
      this == DownloadStatus.queued || this == DownloadStatus.downloading;

  bool get isCompleted => this == DownloadStatus.completed;

  static DownloadStatus fromRaw(String? raw, {bool legacyIsCompleted = false}) {
    switch (raw?.trim().toLowerCase()) {
      case 'queued':
        return DownloadStatus.queued;
      case 'downloading':
        return DownloadStatus.downloading;
      case 'completed':
        return DownloadStatus.completed;
      case 'failed':
        return DownloadStatus.failed;
      case 'cancelled':
        return DownloadStatus.cancelled;
      default:
        return legacyIsCompleted
            ? DownloadStatus.completed
            : DownloadStatus.queued;
    }
  }
}

/// Content filter categories matching Stitch `cadence_ai_downloads_offline_vault`.
enum DownloadCategory {
  track(apiValue: 'track', label: 'Track', pluralLabel: 'Tracks'),
  playlist(apiValue: 'playlist', label: 'Playlist', pluralLabel: 'Playlists'),
  album(apiValue: 'album', label: 'Album', pluralLabel: 'Albums'),
  stem(apiValue: 'stem', label: 'AI Stem', pluralLabel: 'Stems');

  const DownloadCategory({
    required this.apiValue,
    required this.label,
    required this.pluralLabel,
  });

  final String apiValue;
  final String label;
  final String pluralLabel;

  static DownloadCategory fromRaw(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'playlist':
      case 'playlists':
        return DownloadCategory.playlist;
      case 'album':
      case 'albums':
        return DownloadCategory.album;
      case 'stem':
      case 'stems':
        return DownloadCategory.stem;
      case 'track':
      case 'tracks':
      default:
        return DownloadCategory.track;
    }
  }
}

/// Sort orders supported by the Offline Vault & Downloads screen.
enum DownloadSortOrder {
  size(apiValue: 'size', label: 'File Size'),
  recent(apiValue: 'recent', label: 'Recent'),
  title(apiValue: 'title', label: 'Title');

  const DownloadSortOrder({required this.apiValue, required this.label});

  final String apiValue;
  final String label;
}

/// Represents a catalog track eligible for offline download (SRS FR-DL-01).
class DownloadableTrackOption {
  const DownloadableTrackOption({
    required this.trackId,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumId,
    this.albumTitle,
    required this.audioUrl,
    this.artworkUrl,
    this.durationSeconds = 0,
    this.language = MusicLanguage.english,
    this.isDownloadable = true,
    this.isAiSynthesized = false,
  });

  final String trackId;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;
  final String audioUrl;
  final String? artworkUrl;
  final int durationSeconds;
  final MusicLanguage language;
  final bool isDownloadable;
  final bool isAiSynthesized;

  DownloadCategory get defaultCategory =>
      isAiSynthesized ? DownloadCategory.stem : DownloadCategory.track;

  TrackModel toTrackModel() {
    return TrackModel(
      id: trackId,
      title: title,
      artistId: artistId,
      artistName: artistName,
      albumId: albumId,
      albumTitle: albumTitle,
      audioUrl: audioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
      language: language,
    );
  }

  factory DownloadableTrackOption.fromMap(Map<String, dynamic> map) {
    return DownloadableTrackOption(
      trackId: (map['trackId'] as String?) ?? (map['id'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      artistId: (map['artistId'] as String?) ?? '',
      artistName: (map['artistName'] as String?) ?? '',
      albumId: map['albumId'] as String?,
      albumTitle: map['albumTitle'] as String?,
      audioUrl:
          (map['audioUrl'] as String?) ?? (map['downloadUrl'] as String?) ?? '',
      artworkUrl: map['artworkUrl'] as String?,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      language: MusicLanguage.fromCode(map['language'] as String?),
      isDownloadable: (map['isDownloadable'] as bool?) ?? true,
      isAiSynthesized: (map['isAiSynthesized'] as bool?) ?? false,
    );
  }
}

/// Represents an offline track download task and its local storage metadata
/// (SRS FR-DL-01, FR-DL-02, NFR-REL-03).
class DownloadModel {
  const DownloadModel({
    required this.trackId,
    required this.title,
    this.artistId = '',
    this.artistName = '',
    this.albumId,
    this.albumTitle,
    this.artworkUrl,
    this.remoteAudioUrl = '',
    required this.localPath,
    this.durationSeconds = 0,
    this.language = MusicLanguage.english,
    this.quality = 'lossless',
    this.category = DownloadCategory.track,
    DownloadStatus? status,
    this.progress = 0.0,
    this.downloadedBytes = 0,
    this.sizeBytes = 0,
    this.errorMessage,
    this.downloadedAt,
    this.updatedAt,
    this.sha256Checksum,
    this.isVerifiedLocally = false,
    bool? isCompleted,
  }) : status =
           status ??
           ((isCompleted ?? false)
               ? DownloadStatus.completed
               : DownloadStatus.queued);

  final String trackId;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;
  final String? artworkUrl;
  final String remoteAudioUrl;
  final String localPath;
  final int durationSeconds;
  final MusicLanguage language;
  final String quality;
  final DownloadCategory category;
  final DownloadStatus status;
  final double progress;
  final int downloadedBytes;
  final int sizeBytes;
  final String? errorMessage;
  final DateTime? downloadedAt;
  final DateTime? updatedAt;
  final String? sha256Checksum;
  final bool isVerifiedLocally;

  bool get isCompleted => status == DownloadStatus.completed;
  bool get isActive => status.isActive;
  bool get isFailed => status == DownloadStatus.failed;
  bool get isCancelled => status == DownloadStatus.cancelled;
  bool get canPlayOffline =>
      isCompleted && localPath.isNotEmpty && isVerifiedLocally;
  bool get hasSha256 =>
      sha256Checksum != null && sha256Checksum!.trim().length == 64;

  String? get shortChecksum {
    final hash = sha256Checksum?.trim();
    if (hash == null || hash.length < 12) return null;
    return '${hash.substring(0, 8)}...${hash.substring(hash.length - 4)}';
  }

  String get qualityBadgeLabel {
    switch (quality.trim().toLowerCase()) {
      case 'hires':
        return 'HI-RES';
      case 'lossless':
        return 'FLAC';
      case 'standard':
        return 'AAC';
      case 'high':
      default:
        return '320K';
    }
  }

  /// Converts this download into a [TrackModel] pointing to the verified local
  /// `file://` URI so [PlayerProvider] decodes directly from device storage
  /// without network access (SRS NFR-REL-03).
  TrackModel toOfflineTrackModel() {
    final resolvedAudioUrl = canPlayOffline
        ? Uri.file(localPath).toString()
        : remoteAudioUrl;
    return TrackModel(
      id: trackId,
      title: title,
      artistId: artistId,
      artistName: artistName.isNotEmpty ? artistName : 'Unknown Artist',
      albumId: albumId,
      albumTitle: albumTitle,
      audioUrl: resolvedAudioUrl,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
      language: language,
    );
  }

  DownloadModel copyWith({
    String? trackId,
    String? title,
    String? artistId,
    String? artistName,
    String? albumId,
    String? albumTitle,
    String? artworkUrl,
    String? remoteAudioUrl,
    String? localPath,
    int? durationSeconds,
    MusicLanguage? language,
    String? quality,
    DownloadCategory? category,
    DownloadStatus? status,
    double? progress,
    int? downloadedBytes,
    int? sizeBytes,
    String? errorMessage,
    bool clearErrorMessage = false,
    DateTime? downloadedAt,
    DateTime? updatedAt,
    String? sha256Checksum,
    bool? isVerifiedLocally,
  }) {
    return DownloadModel(
      trackId: trackId ?? this.trackId,
      title: title ?? this.title,
      artistId: artistId ?? this.artistId,
      artistName: artistName ?? this.artistName,
      albumId: albumId ?? this.albumId,
      albumTitle: albumTitle ?? this.albumTitle,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      remoteAudioUrl: remoteAudioUrl ?? this.remoteAudioUrl,
      localPath: localPath ?? this.localPath,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      language: language ?? this.language,
      quality: quality ?? this.quality,
      category: category ?? this.category,
      status: status ?? this.status,
      progress: progress ?? this.progress,
      downloadedBytes: downloadedBytes ?? this.downloadedBytes,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      errorMessage: clearErrorMessage
          ? null
          : (errorMessage ?? this.errorMessage),
      downloadedAt: downloadedAt ?? this.downloadedAt,
      updatedAt: updatedAt ?? this.updatedAt,
      sha256Checksum: sha256Checksum ?? this.sha256Checksum,
      isVerifiedLocally: isVerifiedLocally ?? this.isVerifiedLocally,
    );
  }

  factory DownloadModel.fromMap(Map<String, dynamic> map) {
    final legacyCompleted = map['isCompleted'] as bool? ?? false;
    final parsedStatus = DownloadStatus.fromRaw(
      map['status'] as String?,
      legacyIsCompleted: legacyCompleted,
    );
    final rawProgress = (map['progress'] as num?)?.toDouble();
    final progress =
        rawProgress ?? (parsedStatus == DownloadStatus.completed ? 1.0 : 0.0);

    return DownloadModel(
      trackId: (map['trackId'] as String?) ?? '',
      title: (map['title'] as String?) ?? '',
      artistId: (map['artistId'] as String?) ?? '',
      artistName: (map['artistName'] as String?) ?? '',
      albumId: map['albumId'] as String?,
      albumTitle: map['albumTitle'] as String?,
      artworkUrl: map['artworkUrl'] as String?,
      remoteAudioUrl:
          (map['remoteAudioUrl'] as String?) ??
          (map['downloadUrl'] as String?) ??
          (map['audioUrl'] as String?) ??
          '',
      localPath: (map['localPath'] as String?) ?? '',
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      language: MusicLanguage.fromCode(map['language'] as String?),
      quality: (map['quality'] as String?) ?? 'lossless',
      category: DownloadCategory.fromRaw(map['category'] as String?),
      status: parsedStatus,
      progress: progress.clamp(0.0, 1.0),
      downloadedBytes: (map['downloadedBytes'] as num?)?.toInt() ?? 0,
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      errorMessage: map['errorMessage'] as String?,
      downloadedAt: _parseDate(map['downloadedAt']),
      updatedAt: _parseDate(map['updatedAt']),
      sha256Checksum: map['sha256Checksum'] as String?,
      isVerifiedLocally: map['isVerifiedLocally'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'trackId': trackId,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'artworkUrl': artworkUrl,
      'remoteAudioUrl': remoteAudioUrl,
      'localPath': localPath,
      'durationSeconds': durationSeconds,
      'language': language.code,
      'quality': quality,
      'category': category.apiValue,
      'status': status.apiValue,
      'progress': progress,
      'downloadedBytes': downloadedBytes,
      'sizeBytes': sizeBytes,
      'errorMessage': errorMessage,
      'downloadedAt': downloadedAt?.toUtc().toIso8601String(),
      'updatedAt': updatedAt?.toUtc().toIso8601String(),
      'sha256Checksum': sha256Checksum,
      'isVerifiedLocally': isVerifiedLocally,
      'isCompleted': isCompleted,
    };
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String && raw.isNotEmpty) {
      return DateTime.tryParse(raw)?.toUtc();
    }
    return null;
  }
}

/// Real device storage telemetry computed directly from Cadence AI's local
/// app-private offline vault and cache directories (zero fabricated OS metrics).
class VaultStorageSnapshot {
  const VaultStorageSnapshot({
    this.verifiedAudioBytes = 0,
    this.verifiedStemBytes = 0,
    this.tempOrOrphanBytes = 0,
    this.appCacheBytes = 0,
    this.manifestBytes = 0,
    this.verifiedFileCount = 0,
    this.verifiedAudioCount = 0,
    this.verifiedStemCount = 0,
    this.orphanFileCount = 0,
    this.corruptedFileCount = 0,
    this.lastVerifiedAt,
  });

  final int verifiedAudioBytes;
  final int verifiedStemBytes;
  final int tempOrOrphanBytes;
  final int appCacheBytes;
  final int manifestBytes;
  final int verifiedFileCount;
  final int verifiedAudioCount;
  final int verifiedStemCount;
  final int orphanFileCount;
  final int corruptedFileCount;
  final DateTime? lastVerifiedAt;

  int get totalVerifiedMediaBytes => verifiedAudioBytes + verifiedStemBytes;
  int get totalCacheBytes => tempOrOrphanBytes + appCacheBytes;
  int get totalVaultDiskBytes =>
      verifiedAudioBytes +
      verifiedStemBytes +
      tempOrOrphanBytes +
      appCacheBytes +
      manifestBytes;
}
