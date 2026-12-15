/// Allowed offline download lifecycle states (SRS FR-DL-02).
abstract final class DownloadStatusValues {
  static const String queued = 'queued';
  static const String downloading = 'downloading';
  static const String completed = 'completed';
  static const String failed = 'failed';
  static const String cancelled = 'cancelled';

  static const Set<String> all = <String>{
    queued,
    downloading,
    completed,
    failed,
    cancelled,
  };
}

/// Allowed offline download vault categories matching Stitch & SRS Screen 12.
abstract final class DownloadCategoryValues {
  static const String track = 'track';
  static const String playlist = 'playlist';
  static const String album = 'album';
  static const String stem = 'stem';

  static const Set<String> all = <String>{track, playlist, album, stem};
}

/// Allowed audio download quality tiers aligned with `users.preferences.audio`.
abstract final class DownloadQualityValues {
  static const String standard = 'standard';
  static const String high = 'high';
  static const String lossless = 'lossless';
  static const String hires = 'hires';

  static const Set<String> all = <String>{standard, high, lossless, hires};
}

/// Canonical track eligibility record retrieved from MongoDB `tracks` to enforce
/// SRS FR-DL-01 (only licensed/downloadable content may be stored offline).
class DownloadableTrackCandidate {
  const DownloadableTrackCandidate({
    required this.trackId,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumId,
    this.albumTitle,
    required this.audioUrl,
    this.artworkUrl,
    this.durationSeconds = 0,
    this.language = 'en',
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
  final String language;
  final bool isDownloadable;
  final bool isAiSynthesized;

  bool get canDownloadOffline => isDownloadable && audioUrl.trim().isNotEmpty;

  factory DownloadableTrackCandidate.fromTrackDocument(
    Map<String, dynamic> doc,
  ) {
    final rawDownloadable = doc['isDownloadable'];
    final rawOfflineAllowed = doc['offlineAllowed'];
    final rawLicenseOffline = doc['licenseAllowsOffline'];
    final permitted =
        rawDownloadable != false &&
        rawOfflineAllowed != false &&
        rawLicenseOffline != false;

    return DownloadableTrackCandidate(
      trackId: (doc['trackId'] as String?) ?? '',
      title: (doc['title'] as String?) ?? '',
      artistId: (doc['artistId'] as String?) ?? '',
      artistName: (doc['artistName'] as String?) ?? '',
      albumId: doc['albumId'] as String?,
      albumTitle: doc['albumTitle'] as String?,
      audioUrl: (doc['audioUrl'] as String?) ?? '',
      artworkUrl: doc['artworkUrl'] as String?,
      durationSeconds: (doc['durationSeconds'] as num?)?.toInt() ?? 0,
      language: (doc['language'] as String?) ?? 'en',
      isDownloadable: permitted,
      isAiSynthesized: (doc['isAiSynthesized'] as bool?) ?? false,
    );
  }

  Map<String, Object?> toApiJson() {
    return <String, Object?>{
      'id': trackId,
      'trackId': trackId,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'audioUrl': audioUrl,
      'artworkUrl': artworkUrl,
      'durationSeconds': durationSeconds,
      'language': language,
      'isDownloadable': canDownloadOffline,
      'isAiSynthesized': isAiSynthesized,
    };
  }
}

/// Owner-scoped offline download metadata record stored in MongoDB `downloads`.
///
/// Audio binaries are never stored in this collection; files live on the user's
/// local device storage while this record tracks licensing approval, metadata,
/// and cross-session synchronization (SRS FR-DL-01, FR-DL-02).
class DownloadRecordModel {
  const DownloadRecordModel({
    required this.downloadId,
    required this.userId,
    required this.trackId,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumId,
    this.albumTitle,
    this.artworkUrl,
    required this.audioUrl,
    this.durationSeconds = 0,
    this.language = 'en',
    this.category = DownloadCategoryValues.track,
    this.quality = DownloadQualityValues.high,
    this.status = DownloadStatusValues.queued,
    this.sizeBytes = 0,
    this.downloadedAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String downloadId;
  final String userId;
  final String trackId;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;
  final String? artworkUrl;
  final String audioUrl;
  final int durationSeconds;
  final String language;
  final String category;
  final String quality;
  final String status;
  final int sizeBytes;
  final DateTime? downloadedAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  DownloadRecordModel copyWith({
    String? downloadId,
    String? userId,
    String? trackId,
    String? title,
    String? artistId,
    String? artistName,
    String? albumId,
    String? albumTitle,
    String? artworkUrl,
    String? audioUrl,
    int? durationSeconds,
    String? language,
    String? category,
    String? quality,
    String? status,
    int? sizeBytes,
    DateTime? downloadedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return DownloadRecordModel(
      downloadId: downloadId ?? this.downloadId,
      userId: userId ?? this.userId,
      trackId: trackId ?? this.trackId,
      title: title ?? this.title,
      artistId: artistId ?? this.artistId,
      artistName: artistName ?? this.artistName,
      albumId: albumId ?? this.albumId,
      albumTitle: albumTitle ?? this.albumTitle,
      artworkUrl: artworkUrl ?? this.artworkUrl,
      audioUrl: audioUrl ?? this.audioUrl,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      language: language ?? this.language,
      category: category ?? this.category,
      quality: quality ?? this.quality,
      status: status ?? this.status,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      downloadedAt: downloadedAt ?? this.downloadedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory DownloadRecordModel.fromDocument(Map<String, dynamic> doc) {
    return DownloadRecordModel(
      downloadId: (doc['downloadId'] as String?) ?? '',
      userId: (doc['userId'] as String?) ?? '',
      trackId: (doc['trackId'] as String?) ?? '',
      title: (doc['title'] as String?) ?? '',
      artistId: (doc['artistId'] as String?) ?? '',
      artistName: (doc['artistName'] as String?) ?? '',
      albumId: doc['albumId'] as String?,
      albumTitle: doc['albumTitle'] as String?,
      artworkUrl: doc['artworkUrl'] as String?,
      audioUrl: (doc['audioUrl'] as String?) ?? '',
      durationSeconds: (doc['durationSeconds'] as num?)?.toInt() ?? 0,
      language: (doc['language'] as String?) ?? 'en',
      category: (doc['category'] as String?) ?? DownloadCategoryValues.track,
      quality: (doc['quality'] as String?) ?? DownloadQualityValues.high,
      status: (doc['status'] as String?) ?? DownloadStatusValues.queued,
      sizeBytes: (doc['sizeBytes'] as num?)?.toInt() ?? 0,
      downloadedAt: _parseDate(doc['downloadedAt']),
      createdAt:
          _parseDate(doc['createdAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      updatedAt:
          _parseDate(doc['updatedAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  Map<String, dynamic> toDocument() {
    return <String, dynamic>{
      'downloadId': downloadId,
      'userId': userId,
      'trackId': trackId,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'artworkUrl': artworkUrl,
      'audioUrl': audioUrl,
      'durationSeconds': durationSeconds,
      'language': language,
      'category': category,
      'quality': quality,
      'status': status,
      'sizeBytes': sizeBytes,
      'downloadedAt': downloadedAt?.toUtc(),
      'createdAt': createdAt.toUtc(),
      'updatedAt': updatedAt.toUtc(),
    };
  }

  Map<String, Object?> toApiJson() {
    return <String, Object?>{
      'downloadId': downloadId,
      'trackId': trackId,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'artworkUrl': artworkUrl,
      'audioUrl': audioUrl,
      'downloadUrl': audioUrl,
      'durationSeconds': durationSeconds,
      'language': language,
      'category': category,
      'quality': quality,
      'status': status,
      'sizeBytes': sizeBytes,
      'isCompleted': status == DownloadStatusValues.completed,
      'downloadedAt': downloadedAt?.toUtc().toIso8601String(),
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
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
