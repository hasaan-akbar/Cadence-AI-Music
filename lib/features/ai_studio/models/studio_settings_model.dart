/// Configuration parameters for AI music synthesis and stem isolation.
class StudioSettingsModel {
  const StudioSettingsModel({
    this.bpm = 120,
    this.prompt = '',
    this.vocalsVolume = 1.0,
    this.drumsVolume = 1.0,
    this.bassVolume = 1.0,
    this.otherVolume = 1.0,
  });

  final int bpm;
  final String prompt;
  final double vocalsVolume;
  final double drumsVolume;
  final double bassVolume;
  final double otherVolume;

  factory StudioSettingsModel.fromMap(Map<String, dynamic> map) {
    return StudioSettingsModel(
      bpm: map['bpm'] as int? ?? 120,
      prompt: map['prompt'] as String? ?? '',
      vocalsVolume: (map['vocalsVolume'] as num?)?.toDouble() ?? 1.0,
      drumsVolume: (map['drumsVolume'] as num?)?.toDouble() ?? 1.0,
      bassVolume: (map['bassVolume'] as num?)?.toDouble() ?? 1.0,
      otherVolume: (map['otherVolume'] as num?)?.toDouble() ?? 1.0,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'bpm': bpm,
      'prompt': prompt,
      'vocalsVolume': vocalsVolume,
      'drumsVolume': drumsVolume,
      'bassVolume': bassVolume,
      'otherVolume': otherVolume,
    };
  }
}
