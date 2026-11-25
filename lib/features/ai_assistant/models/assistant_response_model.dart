/// Structured response returned by the Python AI music assistant service.
class AssistantResponseModel {
  const AssistantResponseModel({
    required this.replyText,
    this.recommendedTrackIds = const <String>[],
    this.suggestedPrompts = const <String>[],
  });

  final String replyText;
  final List<String> recommendedTrackIds;
  final List<String> suggestedPrompts;

  factory AssistantResponseModel.fromMap(Map<String, dynamic> map) {
    return AssistantResponseModel(
      replyText: map['replyText'] as String? ?? '',
      recommendedTrackIds: List<String>.from(
        map['recommendedTrackIds'] as Iterable? ?? const <String>[],
      ),
      suggestedPrompts: List<String>.from(
        map['suggestedPrompts'] as Iterable? ?? const <String>[],
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'replyText': replyText,
      'recommendedTrackIds': recommendedTrackIds,
      'suggestedPrompts': suggestedPrompts,
    };
  }
}
