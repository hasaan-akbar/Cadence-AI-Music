import '../../../shared/enums/audio_source_type.dart';
import '../../../shared/enums/music_language.dart';

/// Represents a playable audio track from either online streaming or on-device
/// local storage.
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
  final int? trackNumber;
  final DateTime? importedAt;

  Duration get duration => Duration(seconds: durationSeconds);
  bool get isLocal => sourceType == AudioSourceType.local;
  bool get isJamendo => sourceType == AudioSourceType.jamendo;
  bool get isOnline => sourceType != AudioSourceType.local;

  factory TrackModel.fromMap(Map<String, dynamic> map) {
    final rawImportedAt = map['importedAt'];
    return TrackModel(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      artistId: map['artistId'] as String? ?? '',
      artistName: map['artistName'] as String? ?? '',
      albumId: map['albumId'] as String?,
      albumTitle: map['albumTitle'] as String?,
      audioUrl: map['audioUrl'] as String? ?? '',
      artworkUrl: map['artworkUrl'] as String?,
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 0,
      language: MusicLanguage.fromCode(map['language'] as String?),
      sourceType: AudioSourceType.fromCode(map['sourceType'] as String?),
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
      if (trackNumber != null) 'trackNumber': trackNumber,
      if (importedAt != null)
        'importedAt': importedAt!.toUtc().toIso8601String(),
    };
  }
}
