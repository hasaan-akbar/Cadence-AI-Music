/// Represents an AI-generated music discovery recommendation or sound archetype.
class RecommendationModel {
  const RecommendationModel({
    required this.id,
    required this.trackId,
    required this.title,
    required this.reason,
    this.matchScore = 0.0,
  });

  final String id;
  final String trackId;
  final String title;
  final String reason;
  final double matchScore;

  factory RecommendationModel.fromMap(Map<String, dynamic> map) {
    return RecommendationModel(
      id: map['id'] as String? ?? '',
      trackId: map['trackId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      reason: map['reason'] as String? ?? '',
      matchScore: (map['matchScore'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'id': id,
      'trackId': trackId,
      'title': title,
      'reason': reason,
      'matchScore': matchScore,
    };
  }
}
