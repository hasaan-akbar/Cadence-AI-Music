/// Parameters and result metadata for AI playlist generation.
class PlaylistGenerationModel {
  const PlaylistGenerationModel({
    required this.prompt,
    required this.mood,
    this.targetDurationMinutes = 30,
    this.generatedTrackIds = const <String>[],
  });

  final String prompt;
  final String mood;
  final int targetDurationMinutes;
  final List<String> generatedTrackIds;

  factory PlaylistGenerationModel.fromMap(Map<String, dynamic> map) {
    return PlaylistGenerationModel(
      prompt: map['prompt'] as String? ?? '',
      mood: map['mood'] as String? ?? '',
      targetDurationMinutes: map['targetDurationMinutes'] as int? ?? 30,
      generatedTrackIds: List<String>.from(
        map['generatedTrackIds'] as Iterable? ?? const <String>[],
      ),
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'prompt': prompt,
      'mood': mood,
      'targetDurationMinutes': targetDurationMinutes,
      'generatedTrackIds': generatedTrackIds,
    };
  }
}
