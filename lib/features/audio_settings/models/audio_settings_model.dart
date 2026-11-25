/// User preferences for streaming quality, equalizer bands, and crossfade.
class AudioSettingsModel {
  const AudioSettingsModel({
    this.streamingQuality = 'High',
    this.downloadQuality = 'Lossless',
    this.crossfadeSeconds = 0,
    this.normalizeVolume = true,
    this.equalizerBands = const <double>[0, 0, 0, 0, 0],
  });

  final String streamingQuality;
  final String downloadQuality;
  final int crossfadeSeconds;
  final bool normalizeVolume;
  final List<double> equalizerBands;

  factory AudioSettingsModel.fromMap(Map<String, dynamic> map) {
    return AudioSettingsModel(
      streamingQuality: map['streamingQuality'] as String? ?? 'High',
      downloadQuality: map['downloadQuality'] as String? ?? 'Lossless',
      crossfadeSeconds: map['crossfadeSeconds'] as int? ?? 0,
      normalizeVolume: map['normalizeVolume'] as bool? ?? true,
      equalizerBands:
          (map['equalizerBands'] as Iterable?)
              ?.map((e) => (e as num).toDouble())
              .toList() ??
          const <double>[0, 0, 0, 0, 0],
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'streamingQuality': streamingQuality,
      'downloadQuality': downloadQuality,
      'crossfadeSeconds': crossfadeSeconds,
      'normalizeVolume': normalizeVolume,
      'equalizerBands': equalizerBands,
    };
  }
}
