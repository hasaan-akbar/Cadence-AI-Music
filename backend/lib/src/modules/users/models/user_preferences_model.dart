/// Validated audio quality and playback preferences stored inside the canonical
/// MongoDB `users` document under `preferences.audio` (SRS FR-AUDIO-01,
/// FR-SET-01, Screen 08, US-13). Avoids creating duplicate settings storage.
class AudioPreferencesModel {
  const AudioPreferencesModel({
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

  factory AudioPreferencesModel.fromDocument(Map<String, dynamic>? raw) {
    if (raw == null || raw.isEmpty) {
      return const AudioPreferencesModel();
    }
    final rawBands = raw['equalizerBands'];
    final bands = rawBands is List && rawBands.length == 5
        ? rawBands
              .map(
                (item) =>
                    (item is num ? item.toDouble() : 0.0).clamp(-12.0, 12.0),
              )
              .toList(growable: false)
        : const <double>[0, 0, 0, 0, 0];

    return AudioPreferencesModel(
      streamingQuality: _normalizeQuality(
        raw['streamingQuality'],
        fallback: 'high',
      ),
      wifiStreamingQuality: _normalizeQuality(
        raw['wifiStreamingQuality'],
        fallback: 'lossless',
      ),
      downloadQuality: _normalizeQuality(
        raw['downloadQuality'],
        fallback: 'lossless',
      ),
      crossfadeSeconds: (raw['crossfadeSeconds'] is num)
          ? (raw['crossfadeSeconds'] as num).round().clamp(0, 12)
          : 0,
      gaplessPlayback: (raw['gaplessPlayback'] as bool?) ?? true,
      normalizeVolume: (raw['normalizeVolume'] as bool?) ?? true,
      monoAudio: (raw['monoAudio'] as bool?) ?? false,
      channelBalance: (raw['channelBalance'] is num)
          ? (raw['channelBalance'] as num).toDouble().clamp(-1.0, 1.0)
          : 0.0,
      bufferProfile: _normalizeBuffer(raw['bufferProfile']),
      equalizerEnabled: (raw['equalizerEnabled'] as bool?) ?? false,
      equalizerPreset: _normalizePreset(raw['equalizerPreset']),
      equalizerPreampDb: (raw['equalizerPreampDb'] is num)
          ? (raw['equalizerPreampDb'] as num).toDouble().clamp(0.0, 6.0)
          : 0.0,
      equalizerBands: bands,
    );
  }

  static String _normalizePreset(Object? raw) {
    final normalized = raw?.toString().trim().toLowerCase() ?? '';
    const allowed = <String>{
      'flat',
      'bass_boost',
      'vocal_clarity',
      'electronic',
      'acoustic',
      'late_night',
      'custom',
    };
    return allowed.contains(normalized) ? normalized : 'flat';
  }

  static String _normalizeQuality(Object? raw, {required String fallback}) {
    final normalized = raw?.toString().trim().toLowerCase() ?? '';
    switch (normalized) {
      case 'standard':
      case 'low':
      case 'normal':
        return 'standard';
      case 'high':
        return 'high';
      case 'lossless':
        return 'lossless';
      case 'hires':
      case 'hi_res':
      case 'hi-res':
        return 'hires';
      default:
        return fallback;
    }
  }

  static String _normalizeBuffer(Object? raw) {
    final normalized = raw?.toString().trim().toLowerCase() ?? '';
    if (normalized == 'low' ||
        normalized == 'standard' ||
        normalized == 'eco') {
      return normalized;
    }
    return 'standard';
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'streamingQuality': streamingQuality,
    'wifiStreamingQuality': wifiStreamingQuality,
    'downloadQuality': downloadQuality,
    'crossfadeSeconds': crossfadeSeconds,
    'gaplessPlayback': gaplessPlayback,
    'normalizeVolume': normalizeVolume,
    'monoAudio': monoAudio,
    'channelBalance': channelBalance,
    'bufferProfile': bufferProfile,
    'equalizerEnabled': equalizerEnabled,
    'equalizerPreset': equalizerPreset,
    'equalizerPreampDb': equalizerPreampDb,
    'equalizerBands': equalizerBands,
  };
}

/// User onboarding, listening, app, and audio preferences stored inside the
/// MongoDB `users` document (`preferences` subdocument + `onboardingCompleted`).
class UserPreferencesModel {
  const UserPreferencesModel({
    required this.userId,
    this.favoriteGenres = const <String>[],
    this.preferredLanguage = 'en',
    this.darkMode = true,
    this.onboardingCompleted = false,
    this.pushNotificationsEnabled = true,
    this.dataSaverMode = false,
    this.wifiOnlyDownloads = true,
    this.aiCopilotEnabled = true,
    this.privateSession = false,
    this.personalizationEnabled = true,
    this.saveListeningHistory = true,
    this.analyticsEnabled = true,
    this.aiModelTrainingOptIn = false,
    this.audio = const AudioPreferencesModel(),
    this.updatedAt,
  });

  final String userId;
  final List<String> favoriteGenres;
  final String preferredLanguage;
  final bool darkMode;
  final bool onboardingCompleted;
  final bool pushNotificationsEnabled;
  final bool dataSaverMode;
  final bool wifiOnlyDownloads;
  final bool aiCopilotEnabled;
  final bool privateSession;
  final bool personalizationEnabled;
  final bool saveListeningHistory;
  final bool analyticsEnabled;
  final bool aiModelTrainingOptIn;
  final AudioPreferencesModel audio;
  final DateTime? updatedAt;

  Map<String, Object?> toJson() => <String, Object?>{
    'userId': userId,
    'favoriteGenres': favoriteGenres,
    'preferredLanguage': preferredLanguage,
    'darkMode': darkMode,
    'onboardingCompleted': onboardingCompleted,
    'pushNotificationsEnabled': pushNotificationsEnabled,
    'dataSaverMode': dataSaverMode,
    'wifiOnlyDownloads': wifiOnlyDownloads,
    'aiCopilotEnabled': aiCopilotEnabled,
    'privateSession': privateSession,
    'personalizationEnabled': personalizationEnabled,
    'saveListeningHistory': saveListeningHistory,
    'analyticsEnabled': analyticsEnabled,
    'aiModelTrainingOptIn': aiModelTrainingOptIn,
    'audio': audio.toJson(),
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
  };
}
