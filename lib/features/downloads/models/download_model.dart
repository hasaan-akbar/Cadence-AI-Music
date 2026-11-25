/// Represents an offline track download task and its local storage metadata.
class DownloadModel {
  const DownloadModel({
    required this.trackId,
    required this.title,
    required this.localPath,
    this.progress = 0.0,
    this.sizeBytes = 0,
    this.isCompleted = false,
  });

  final String trackId;
  final String title;
  final String localPath;
  final double progress;
  final int sizeBytes;
  final bool isCompleted;

  factory DownloadModel.fromMap(Map<String, dynamic> map) {
    return DownloadModel(
      trackId: map['trackId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      localPath: map['localPath'] as String? ?? '',
      progress: (map['progress'] as num?)?.toDouble() ?? 0.0,
      sizeBytes: map['sizeBytes'] as int? ?? 0,
      isCompleted: map['isCompleted'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'trackId': trackId,
      'title': title,
      'localPath': localPath,
      'progress': progress,
      'sizeBytes': sizeBytes,
      'isCompleted': isCompleted,
    };
  }
}
