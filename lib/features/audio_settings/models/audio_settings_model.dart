import 'package:flutter/foundation.dart';

/// Supported streaming and download quality tiers matching SRS FR-AUDIO-01,
/// Screen 08, and Stitch `cadence_ai_audio_settings_lossless_engine`.
enum AudioQualityTier {
  standard(
    apiValue: 'standard',
    title: 'Standard Sound',
    shortTag: 'AAC',
    specSubtitle: '160 kbps AAC • Low data usage (~1.2 MB/min)',
    summaryLabel: '160 kbps AAC',
    isHighData: false,
  ),
  high(
    apiValue: 'high',
    title: 'High Fidelity',
    shortTag: '320K',
    specSubtitle: '320 kbps Opus/MP3 • Balanced default quality',
    summaryLabel: '320 kbps High Fidelity',
    isHighData: false,
  ),
  lossless(
    apiValue: 'lossless',
    title: 'Lossless CD Master',
    shortTag: 'FLAC',
    specSubtitle: '16-bit / 44.1 kHz FLAC • Uncompressed bitstream',
    summaryLabel: '16-bit / 44.1 kHz FLAC',
    isHighData: true,
  ),
  hires(
    apiValue: 'hires',
    title: 'Hi-Res Studio Master',
    shortTag: 'HI-RES',
    specSubtitle: '24-bit / 96–192 kHz • High data consumption',
    summaryLabel: '24-bit / 96–192 kHz Hi-Res',
    isHighData: true,
  );

  const AudioQualityTier({
    required this.apiValue,
    required this.title,
    required this.shortTag,
    required this.specSubtitle,
    required this.summaryLabel,
    required this.isHighData,
  });

  final String apiValue;
  final String title;
  final String shortTag;
  final String specSubtitle;
  final String summaryLabel;
  final bool isHighData;

  static AudioQualityTier fromRaw(
    String? raw, {
    AudioQualityTier fallback = AudioQualityTier.high,
  }) {
    switch (raw?.trim().toLowerCase()) {
      case 'standard':
      case 'low':
      case 'normal':
        return AudioQualityTier.standard;
      case 'high':
      case 'high fidelity':
        return AudioQualityTier.high;
      case 'lossless':
      case 'lossless cd master':
        return AudioQualityTier.lossless;
      case 'hires':
      case 'hi_res':
      case 'hi-res':
      case 'hi-res studio master':
        return AudioQualityTier.hires;
      default:
        return fallback;
    }
  }
}

/// Supported playback buffer strategy presets.
enum AudioBufferProfile {
  low(apiValue: 'low', label: 'Low', caption: 'Faster start'),
  standard(apiValue: 'standard', label: 'Standard', caption: 'Balanced'),
  eco(apiValue: 'eco', label: 'Eco', caption: 'Battery saver');

  const AudioBufferProfile({
    required this.apiValue,
    required this.label,
    required this.caption,
  });

  final String apiValue;
  final String label;
  final String caption;

  static AudioBufferProfile fromRaw(String? raw) {
    switch (raw?.trim().toLowerCase()) {
      case 'low':
        return AudioBufferProfile.low;
      case 'eco':
        return AudioBufferProfile.eco;
      default:
        return AudioBufferProfile.standard;
    }
  }
}

/// Built-in 5-band equalizer presets matching canonical Android AudioEffect
/// center frequencies (`60 Hz`, `230 Hz`, `910 Hz`, `3.6 kHz`, `14 kHz`) and
/// SRS FR-AUDIO-02 / Screen 15.
enum EqualizerPreset {
  flat(
    apiValue: 'flat',
    label: 'Flat Reference',
    bands: <double>[0.0, 0.0, 0.0, 0.0, 0.0],
  ),
  bassBoost(
    apiValue: 'bass_boost',
    label: 'Bass Boost',
    bands: <double>[5.0, 3.0, 0.0, 1.0, 2.0],
  ),
  vocalClarity(
    apiValue: 'vocal_clarity',
    label: 'Vocal Clarity',
    bands: <double>[-2.0, 1.0, 4.0, 3.0, 1.0],
  ),
  electronic(
    apiValue: 'electronic',
    label: 'Electronic Pulse',
    bands: <double>[4.5, 2.0, -1.5, 2.5, 4.0],
  ),
  acoustic(
    apiValue: 'acoustic',
    label: 'Acoustic Warmth',
    bands: <double>[2.0, 3.0, 1.5, 0.5, -1.0],
  ),
  lateNight(
    apiValue: 'late_night',
    label: 'Late Night',
    bands: <double>[2.5, 1.0, -1.0, -2.0, -3.0],
  ),
  custom(
    apiValue: 'custom',
    label: 'Custom',
    bands: <double>[0.0, 0.0, 0.0, 0.0, 0.0],
  );

  const EqualizerPreset({
    required this.apiValue,
    required this.label,
    required this.bands,
  });

  final String apiValue;
  final String label;
  final List<double> bands;

  static EqualizerPreset fromRaw(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    for (final preset in EqualizerPreset.values) {
      if (preset.apiValue == normalized) return preset;
    }
    return EqualizerPreset.flat;
  }
}

/// User preferences for audio streaming quality, downloads, playback
/// transitions, normalization, balance, and equalizer bands (SRS FR-AUDIO-01,
/// FR-AUDIO-02, FR-SET-01, Screen 08, Screen 15, US-13).
///
/// Persisted under the canonical MongoDB `users.preferences.audio` subdocument
/// via `/api/v1/users/me/preferences` (zero duplicate storage).
class AudioSettingsModel {
  const AudioSettingsModel({
    this.streamingQuality = 'high',
    this.wifiStreamingQuality = 'lossless',
    this.downloadQuality = 'lossless',
    this.crossfadeSeconds = 0,
    this.gaplessPlayback = true,
    this.normalizeVolume = true,
    this.monoAudio = false,
    this.channelBalance = 0.0,
    this.bufferProfile = 'standard',
    this.equalizerEnabled = false,
    this.equalizerPreset = 'flat',
    this.equalizerPreampDb = 0.0,
    this.equalizerBands = const <double>[0, 0, 0, 0, 0],
  });

  static const AudioSettingsModel defaults = AudioSettingsModel();

  final String streamingQuality;
  final String wifiStreamingQuality;
  final String downloadQuality;
  final int crossfadeSeconds;
  final bool gaplessPlayback;
  final bool normalizeVolume;
  final bool monoAudio;
  final double channelBalance;
  final String bufferProfile;
  final bool equalizerEnabled;
  final String equalizerPreset;
  final double equalizerPreampDb;
  final List<double> equalizerBands;

  AudioQualityTier get streamingTier => AudioQualityTier.fromRaw(
    streamingQuality,
    fallback: AudioQualityTier.high,
  );

  AudioQualityTier get wifiStreamingTier => AudioQualityTier.fromRaw(
    wifiStreamingQuality,
    fallback: AudioQualityTier.lossless,
  );

  AudioQualityTier get downloadTier => AudioQualityTier.fromRaw(
    downloadQuality,
    fallback: AudioQualityTier.lossless,
  );

  AudioBufferProfile get resolvedBufferProfile =>
      AudioBufferProfile.fromRaw(bufferProfile);

  EqualizerPreset get resolvedEqualizerPreset =>
      EqualizerPreset.fromRaw(equalizerPreset);

  AudioSettingsModel copyWith({
    String? streamingQuality,
    String? wifiStreamingQuality,
    String? downloadQuality,
    int? crossfadeSeconds,
    bool? gaplessPlayback,
    bool? normalizeVolume,
    bool? monoAudio,
    double? channelBalance,
    String? bufferProfile,
    bool? equalizerEnabled,
    String? equalizerPreset,
    double? equalizerPreampDb,
    List<double>? equalizerBands,
  }) {
    return AudioSettingsModel(
      streamingQuality: streamingQuality ?? this.streamingQuality,
      wifiStreamingQuality: wifiStreamingQuality ?? this.wifiStreamingQuality,
      downloadQuality: downloadQuality ?? this.downloadQuality,
      crossfadeSeconds: (crossfadeSeconds ?? this.crossfadeSeconds).clamp(
        0,
        12,
      ),
      gaplessPlayback: gaplessPlayback ?? this.gaplessPlayback,
      normalizeVolume: normalizeVolume ?? this.normalizeVolume,
      monoAudio: monoAudio ?? this.monoAudio,
      channelBalance: (channelBalance ?? this.channelBalance).clamp(-1.0, 1.0),
      bufferProfile: bufferProfile ?? this.bufferProfile,
      equalizerEnabled: equalizerEnabled ?? this.equalizerEnabled,
      equalizerPreset: equalizerPreset ?? this.equalizerPreset,
      equalizerPreampDb: (equalizerPreampDb ?? this.equalizerPreampDb).clamp(
        0.0,
        6.0,
      ),
      equalizerBands: equalizerBands ?? this.equalizerBands,
    );
  }

  factory AudioSettingsModel.fromMap(Map<String, dynamic> map) {
    final rawBands = map['equalizerBands'];
    final bands = rawBands is List && rawBands.length == 5
        ? rawBands
              .map((e) => (e is num ? e.toDouble() : 0.0).clamp(-12.0, 12.0))
              .toList(growable: false)
        : const <double>[0, 0, 0, 0, 0];

    return AudioSettingsModel(
      streamingQuality: AudioQualityTier.fromRaw(
        map['streamingQuality'] as String?,
        fallback: AudioQualityTier.high,
      ).apiValue,
      wifiStreamingQuality: AudioQualityTier.fromRaw(
        map['wifiStreamingQuality'] as String?,
        fallback: AudioQualityTier.lossless,
      ).apiValue,
      downloadQuality: AudioQualityTier.fromRaw(
        map['downloadQuality'] as String?,
        fallback: AudioQualityTier.lossless,
      ).apiValue,
      crossfadeSeconds:
          (map['crossfadeSeconds'] as num?)?.round().clamp(0, 12) ?? 0,
      gaplessPlayback: (map['gaplessPlayback'] as bool?) ?? true,
      normalizeVolume: (map['normalizeVolume'] as bool?) ?? true,
      monoAudio: (map['monoAudio'] as bool?) ?? false,
      channelBalance:
          (map['channelBalance'] as num?)?.toDouble().clamp(-1.0, 1.0) ?? 0.0,
      bufferProfile: AudioBufferProfile.fromRaw(map['bufferProfile'] as String?)
          .apiValue,
      equalizerEnabled: (map['equalizerEnabled'] as bool?) ?? false,
      equalizerPreset: EqualizerPreset.fromRaw(
        map['equalizerPreset'] as String?,
      ).apiValue,
      equalizerPreampDb:
          (map['equalizerPreampDb'] as num?)?.toDouble().clamp(0.0, 6.0) ?? 0.0,
      equalizerBands: bands,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'streamingQuality': streamingTier.apiValue,
      'wifiStreamingQuality': wifiStreamingTier.apiValue,
      'downloadQuality': downloadTier.apiValue,
      'crossfadeSeconds': crossfadeSeconds.clamp(0, 12),
      'gaplessPlayback': gaplessPlayback,
      'normalizeVolume': normalizeVolume,
      'monoAudio': monoAudio,
      'channelBalance': double.parse(
        channelBalance.clamp(-1.0, 1.0).toStringAsFixed(2),
      ),
      'bufferProfile': resolvedBufferProfile.apiValue,
      'equalizerEnabled': equalizerEnabled,
      'equalizerPreset': resolvedEqualizerPreset.apiValue,
      'equalizerPreampDb': double.parse(
        equalizerPreampDb.clamp(0.0, 6.0).toStringAsFixed(1),
      ),
      'equalizerBands': equalizerBands
          .take(5)
          .map((v) => double.parse(v.clamp(-12.0, 12.0).toStringAsFixed(1)))
          .toList(growable: false),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AudioSettingsModel &&
        other.streamingTier == streamingTier &&
        other.wifiStreamingTier == wifiStreamingTier &&
        other.downloadTier == downloadTier &&
        other.crossfadeSeconds == crossfadeSeconds &&
        other.gaplessPlayback == gaplessPlayback &&
        other.normalizeVolume == normalizeVolume &&
        other.monoAudio == monoAudio &&
        other.channelBalance == channelBalance &&
        other.resolvedBufferProfile == resolvedBufferProfile &&
        other.equalizerEnabled == equalizerEnabled &&
        other.resolvedEqualizerPreset == resolvedEqualizerPreset &&
        other.equalizerPreampDb == equalizerPreampDb &&
        listEquals(other.equalizerBands, equalizerBands);
  }

  @override
  int get hashCode => Object.hash(
    streamingTier,
    wifiStreamingTier,
    downloadTier,
    crossfadeSeconds,
    gaplessPlayback,
    normalizeVolume,
    monoAudio,
    channelBalance,
    resolvedBufferProfile,
    equalizerEnabled,
    resolvedEqualizerPreset,
    equalizerPreampDb,
    Object.hashAll(equalizerBands),
  );
}
