import '../../../shared/enums/audio_source_type.dart';
import '../../../shared/enums/music_language.dart';

/// Represents a playable audio track from either online streaming or on-device
/// local storage, preserving consistent source identification and licensing /
/// attribution metadata across search, discovery, player, and queue.
class TrackModel {
  const TrackModel({
    required this.id,
    required this.title,
    required this.artistId,
    required this.artistName,
    this.albumId,
    this.albumTitle,
    required this.audioUrl,
    this.artworkUrl,
    this.durationSeconds = 0,
    this.language = MusicLanguage.english,
    this.sourceType = AudioSourceType.online,
    this.sourceTrackId,
    this.genre,
    this.releaseDate,
    this.licenseName,
    this.licenseUrl,
    this.shareUrl,
    this.attributionText,
    this.trackNumber,
    this.importedAt,
  });

  final String id;
  final String title;
  final String artistId;
  final String artistName;
  final String? albumId;
  final String? albumTitle;

  /// Streaming URL (`http(s)://`, `/api/v1/...`) for online tracks, or a
  /// device file path / persistable Android `content://` URI for local tracks.
  final String audioUrl;
  final String? artworkUrl;
  final int durationSeconds;
  final MusicLanguage language;
  final AudioSourceType sourceType;

  /// Original provider-specific track identifier (e.g., numeric Jamendo ID).
  final String? sourceTrackId;
  final String? genre;
  final String? releaseDate;
  final String? licenseName;
  final String? licenseUrl;
  final String? shareUrl;
  final String? attributionText;
  final int? trackNumber;
  final DateTime? importedAt;

  Duration get duration => Duration(seconds: durationSeconds);
  bool get isLocal => sourceType == AudioSourceType.local;
  bool get isJamendo => sourceType == AudioSourceType.jamendo;
  bool get isAudius => sourceType == AudioSourceType.audius;
  bool get isOnline => sourceType != AudioSourceType.local;

  /// Concise plain-text source/license badge (e.g. `Jamendo • CC BY-NC-ND 3.0`
  /// or `Audius • CC BY 4.0`) for tracks that carry third-party source
  /// attribution. Never fabricates a license when none is provided.
  String? get sourceAttributionBadge {
    if (isLocal) return null;
    final cleanLicense = _cleanOptional(licenseName);
    if (isJamendo) {
      return cleanLicense != null ? 'Jamendo • $cleanLicense' : 'Jamendo';
    }
    if (isAudius) {
      return cleanLicense != null ? 'Audius • $cleanLicense' : 'Audius';
    }
    if (cleanLicense != null) return cleanLicense;
    return null;
  }

  /// Plain-text attribution line suitable for credits sheets and clipboard copy.
  String get plainAttributionSummary {
    final explicit = _cleanOptional(attributionText);
    if (explicit != null) return explicit;
    final cleanTitle = title.trim().isNotEmpty ? title.trim() : 'Untitled Track';
    final cleanArtist =
        artistName.trim().isNotEmpty ? artistName.trim() : 'Unknown Artist';
    final parts = <String>[
      '"$cleanTitle" by $cleanArtist',
      if (_cleanOptional(licenseName) != null) _cleanOptional(licenseName)!,
      if (isJamendo)
        'via Jamendo'
      else if (isAudius)
        'via Audius'
      else if (isLocal)
        'On-Device Audio',
    ];
    return parts.join(' — ');
  }

  static String? _cleanOptional(Object? raw) {
    if (raw == null) return null;
    final text = raw
        .toString()
        .replaceAll(RegExp(r'[\x00-\x1F\x7F]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (text.isEmpty) return null;
    final lower = text.toLowerCase();
    if (lower == 'null' || lower == 'undefined' || lower == 'n/a') return null;
    return text;
  }

  static String? _cleanHttpUrl(Object? raw) {
    final text = _cleanOptional(raw);
    if (text == null) return null;
    final uri = Uri.tryParse(text);
    if (uri == null || !uri.hasScheme || uri.host.trim().isEmpty) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'https' && scheme != 'http') return null;
    return uri.toString();
  }

  factory TrackModel.fromMap(Map<String, dynamic> map) {
    final rawImportedAt = map['importedAt'];
    final sourceType = AudioSourceType.fromCode(
      (map['sourceType'] ?? map['source']) as String?,
    );
    final rawId = _cleanOptional(map['id']) ?? '';
    return TrackModel(
      id: rawId,
      title: _cleanOptional(map['title'] ?? map['name']) ?? 'Untitled Track',
      artistId: _cleanOptional(map['artistId']) ?? '',
      artistName: _cleanOptional(map['artistName']) ?? 'Unknown Artist',
      albumId: _cleanOptional(map['albumId']),
      albumTitle: _cleanOptional(map['albumTitle'] ?? map['albumName']),
      audioUrl: _cleanOptional(map['audioUrl']) ?? '',
      artworkUrl: _cleanOptional(map['artworkUrl'] ?? map['albumImage']),
      durationSeconds:
          ((map['durationSeconds'] ?? map['duration']) as num?)?.toInt() ?? 0,
      language: MusicLanguage.fromCode(map['language'] as String?),
      sourceType: sourceType,
      sourceTrackId: _cleanOptional(map['sourceTrackId']),
      genre: _cleanOptional(map['genre']),
      releaseDate: _cleanOptional(map['releaseDate']),
      licenseName: _cleanOptional(map['licenseName']),
      licenseUrl: _cleanHttpUrl(map['licenseUrl']),
      shareUrl: _cleanHttpUrl(map['shareUrl']),
      attributionText: _cleanOptional(map['attributionText']),
      trackNumber: (map['trackNumber'] as num?)?.toInt(),
      importedAt: rawImportedAt is String
          ? DateTime.tryParse(rawImportedAt)?.toUtc()
          : null,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'artistId': artistId,
      'artistName': artistName,
      'albumId': albumId,
      'albumTitle': albumTitle,
      'audioUrl': audioUrl,
      'artworkUrl': artworkUrl,
      'durationSeconds': durationSeconds,
      'language': language.code,
      'sourceType': sourceType.code,
      if (sourceTrackId != null) 'sourceTrackId': sourceTrackId,
      if (genre != null) 'genre': genre,
      if (releaseDate != null) 'releaseDate': releaseDate,
      if (licenseName != null) 'licenseName': licenseName,
      if (licenseUrl != null) 'licenseUrl': licenseUrl,
      if (shareUrl != null) 'shareUrl': shareUrl,
      if (attributionText != null) 'attributionText': attributionText,
      if (trackNumber != null) 'trackNumber': trackNumber,
      if (importedAt != null)
        'importedAt': importedAt!.toUtc().toIso8601String(),
    };
  }
}
