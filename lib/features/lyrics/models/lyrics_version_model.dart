/// Represents a revision or community-synced version of track lyrics.
class LyricsVersionModel {
  const LyricsVersionModel({
    required this.versionId,
    required this.authorId,
    required this.updatedAt,
    this.isVerified = false,
  });

  final String versionId;
  final String authorId;
  final DateTime updatedAt;
  final bool isVerified;

  factory LyricsVersionModel.fromMap(Map<String, dynamic> map) {
    return LyricsVersionModel(
      versionId: map['versionId'] as String? ?? '',
      authorId: map['authorId'] as String? ?? '',
      updatedAt:
          DateTime.tryParse(map['updatedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      isVerified: map['isVerified'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'versionId': versionId,
      'authorId': authorId,
      'updatedAt': updatedAt.toIso8601String(),
      'isVerified': isVerified,
    };
  }
}
