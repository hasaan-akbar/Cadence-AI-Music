import 'lyrics_model.dart';

/// Represents a saved personal lyric version or revision for a track
/// (SRS FR-LYR-08, FR-LYR-09).
class LyricsVersionModel {
  const LyricsVersionModel({
    required this.versionId,
    required this.authorId,
    required this.updatedAt,
    this.isVerified = false,
    this.trackId = '',
    this.versionName = 'Personal Edit',
    this.versionNumber = 1,
    this.lyrics,
  });

  final String versionId;
  final String authorId;
  final DateTime updatedAt;
  final bool isVerified;
  final String trackId;
  final String versionName;
  final int versionNumber;

  /// Full [LyricsModel] snapshot carried by the version payload so reopening a
  /// version displays the exact stored revision without duplicating records.
  final LyricsModel? lyrics;

  int get lineCount => lyrics?.lines.length ?? 0;

  factory LyricsVersionModel.fromMap(Map<String, dynamic> map) {
    final parsedLyrics = (map['lines'] is Iterable)
        ? LyricsModel.fromMap(map)
        : null;
    final id =
        (map['lyricsId'] as String?) ?? (map['versionId'] as String?) ?? '';
    final versionNum = (map['versionNumber'] as num?)?.toInt() ?? 1;
    final name = (map['versionName'] as String?)?.trim();
    return LyricsVersionModel(
      versionId: id,
      authorId:
          (map['ownerId'] as String?) ?? (map['authorId'] as String?) ?? '',
      updatedAt:
          DateTime.tryParse(map['updatedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      isVerified: map['isVerified'] as bool? ?? false,
      trackId: map['trackId'] as String? ?? parsedLyrics?.trackId ?? '',
      versionName: (name != null && name.isNotEmpty)
          ? name
          : 'Personal Edit v$versionNum',
      versionNumber: versionNum,
      lyrics: parsedLyrics,
    );
  }

  LyricsVersionModel copyWith({
    String? versionName,
    DateTime? updatedAt,
    LyricsModel? lyrics,
  }) {
    return LyricsVersionModel(
      versionId: versionId,
      authorId: authorId,
      updatedAt: updatedAt ?? this.updatedAt,
      isVerified: isVerified,
      trackId: trackId,
      versionName: versionName ?? this.versionName,
      versionNumber: versionNumber,
      lyrics: lyrics ?? this.lyrics,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'versionId': versionId,
      'lyricsId': versionId,
      'authorId': authorId,
      'trackId': trackId,
      'versionName': versionName,
      'versionNumber': versionNumber,
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'isVerified': isVerified,
    };
  }
}
