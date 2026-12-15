import '../../../core/constants/api_constants.dart';
import '../../music_player/models/track_model.dart';

/// Configuration parameters for Cadence AI Studio synthesis and stem isolation.
class StudioSettingsModel {
  const StudioSettingsModel({
    this.bpm = 120,
    this.prompt = '',
    this.selectedMoods = const <String>['Deep Focus'],
    this.selectedStems = const <String>['vocals', 'drums', 'bass', 'other'],
    this.musicalKey = 'C Minor',
    this.durationSeconds = 60,
    this.coherence = 75,
    this.saturation = 68,
    this.spatialStage = 'binaural_3d',
    this.atmosphereSpace = 'ethereal_cathedral',
    this.listeningContext = 'Deep Work',
    this.vocalsVolume = 1.0,
    this.drumsVolume = 1.0,
    this.bassVolume = 1.0,
    this.otherVolume = 1.0,
  });

  final int bpm;
  final String prompt;
  final List<String> selectedMoods;
  final List<String> selectedStems;
  final String musicalKey;
  final int durationSeconds;
  final int coherence;
  final int saturation;
  final String spatialStage;
  final String atmosphereSpace;
  final String listeningContext;
  final double vocalsVolume;
  final double drumsVolume;
  final double bassVolume;
  final double otherVolume;

  StudioSettingsModel copyWith({
    int? bpm,
    String? prompt,
    List<String>? selectedMoods,
    List<String>? selectedStems,
    String? musicalKey,
    int? durationSeconds,
    int? coherence,
    int? saturation,
    String? spatialStage,
    String? atmosphereSpace,
    String? listeningContext,
    double? vocalsVolume,
    double? drumsVolume,
    double? bassVolume,
    double? otherVolume,
  }) {
    return StudioSettingsModel(
      bpm: bpm ?? this.bpm,
      prompt: prompt ?? this.prompt,
      selectedMoods: selectedMoods ?? this.selectedMoods,
      selectedStems: selectedStems ?? this.selectedStems,
      musicalKey: musicalKey ?? this.musicalKey,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      coherence: coherence ?? this.coherence,
      saturation: saturation ?? this.saturation,
      spatialStage: spatialStage ?? this.spatialStage,
      atmosphereSpace: atmosphereSpace ?? this.atmosphereSpace,
      listeningContext: listeningContext ?? this.listeningContext,
      vocalsVolume: vocalsVolume ?? this.vocalsVolume,
      drumsVolume: drumsVolume ?? this.drumsVolume,
      bassVolume: bassVolume ?? this.bassVolume,
      otherVolume: otherVolume ?? this.otherVolume,
    );
  }

  factory StudioSettingsModel.fromMap(Map<String, dynamic> map) {
    final rawMoods = map['moods'] ?? map['selectedMoods'];
    final rawStems = map['stemLevels'];
    final stems = rawStems is Map
        ? Map<String, dynamic>.from(rawStems)
        : const <String, dynamic>{};

    return StudioSettingsModel(
      bpm: (map['bpm'] as num?)?.toInt() ?? 120,
      prompt: (map['prompt'] as String?) ?? '',
      selectedMoods: rawMoods is List
          ? rawMoods.whereType<String>().toList(growable: false)
          : const <String>['Deep Focus'],
      musicalKey: (map['musicalKey'] as String?) ?? 'C Minor',
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 60,
      coherence: (map['coherence'] as num?)?.toInt() ?? 75,
      saturation: (map['saturation'] as num?)?.toInt() ?? 68,
      spatialStage: (map['spatialStage'] as String?) ?? 'binaural_3d',
      atmosphereSpace:
          (map['atmosphereSpace'] as String?) ?? 'ethereal_cathedral',
      listeningContext: (map['listeningContext'] as String?) ?? 'Deep Work',
      vocalsVolume:
          (stems['vocals'] as num?)?.toDouble() ??
          (map['vocalsVolume'] as num?)?.toDouble() ??
          1.0,
      drumsVolume:
          (stems['drums'] as num?)?.toDouble() ??
          (map['drumsVolume'] as num?)?.toDouble() ??
          1.0,
      bassVolume:
          (stems['bass'] as num?)?.toDouble() ??
          (map['bassVolume'] as num?)?.toDouble() ??
          1.0,
      otherVolume:
          (stems['other'] as num?)?.toDouble() ??
          (map['otherVolume'] as num?)?.toDouble() ??
          1.0,
    );
  }

  Map<String, dynamic> toMap() {
    return <String, dynamic>{
      'bpm': bpm,
      'prompt': prompt.trim(),
      'moods': selectedMoods,
      'selectedStems': selectedStems,
      'musicalKey': musicalKey,
      'durationSeconds': durationSeconds,
      'coherence': coherence,
      'saturation': saturation,
      'spatialStage': spatialStage,
      'atmosphereSpace': atmosphereSpace,
      'listeningContext': listeningContext,
      'stemLevels': <String, double>{
        'vocals': vocalsVolume,
        'drums': drumsVolume,
        'bass': bassVolume,
        'other': otherVolume,
      },
      'vocalsVolume': vocalsVolume,
      'drumsVolume': drumsVolume,
      'bassVolume': bassVolume,
      'otherVolume': otherVolume,
    };
  }
}

/// Server-reported AI Studio engine capabilities (never fabricated client-side).
class StudioCapabilitiesModel {
  const StudioCapabilitiesModel({
    this.audioSynthesisAvailable = false,
    this.stemIsolationAvailable = false,
    this.provider = 'unconfigured',
    this.modelVersion = 'none',
    this.maxPromptLength = 280,
    this.rateLimitPerMinute = 20,
    this.supportedMoods = const <String>[
      'Energetic',
      'Melancholic',
      'Deep Focus',
      'Euphoric',
      'Ambient Chill',
      'Dark Synth',
    ],
    this.supportedKeys = const <String>[
      'C Minor',
      'A Minor',
      'D Minor',
      'F# Minor',
      'G Major',
      'C Major',
      'E Minor',
    ],
    this.statusMessage,
  });

  final bool audioSynthesisAvailable;
  final bool stemIsolationAvailable;
  final String provider;
  final String modelVersion;
  final int maxPromptLength;
  final int rateLimitPerMinute;
  final List<String> supportedMoods;
  final List<String> supportedKeys;
  final String? statusMessage;

  factory StudioCapabilitiesModel.fromMap(Map<String, dynamic> map) {
    final rawMoods = map['supportedMoods'];
    final rawKeys = map['supportedKeys'];
    return StudioCapabilitiesModel(
      audioSynthesisAvailable:
          (map['audioSynthesisAvailable'] as bool?) ?? false,
      stemIsolationAvailable: (map['stemIsolationAvailable'] as bool?) ?? false,
      provider: (map['provider'] as String?) ?? 'unconfigured',
      modelVersion: (map['modelVersion'] as String?) ?? 'none',
      maxPromptLength: (map['maxPromptLength'] as num?)?.toInt() ?? 280,
      rateLimitPerMinute: (map['rateLimitPerMinute'] as num?)?.toInt() ?? 20,
      supportedMoods: rawMoods is List
          ? rawMoods.whereType<String>().toList(growable: false)
          : const StudioCapabilitiesModel().supportedMoods,
      supportedKeys: rawKeys is List
          ? rawKeys.whereType<String>().toList(growable: false)
          : const StudioCapabilitiesModel().supportedKeys,
      statusMessage: map['statusMessage'] as String?,
    );
  }
}

/// Real per-user acoustic taste profile computed on the backend from MongoDB
/// `listening_history` and `liked_tracks`.
class StudioTasteProfileModel {
  const StudioTasteProfileModel({
    this.hasProfileData = false,
    this.sampleCount = 0,
    this.melodicDensity,
    this.electronicResonance,
    this.harmonicComplexity,
    this.topGenres = const <String>[],
    this.averageBpm,
  });

  final bool hasProfileData;
  final int sampleCount;
  final int? melodicDensity;
  final int? electronicResonance;
  final int? harmonicComplexity;
  final List<String> topGenres;
  final int? averageBpm;

  factory StudioTasteProfileModel.fromMap(Map<String, dynamic> map) {
    final rawGenres = map['topGenres'];
    return StudioTasteProfileModel(
      hasProfileData: (map['hasProfileData'] as bool?) ?? false,
      sampleCount: (map['sampleCount'] as num?)?.toInt() ?? 0,
      melodicDensity: (map['melodicDensity'] as num?)?.toInt(),
      electronicResonance: (map['electronicResonance'] as num?)?.toInt(),
      harmonicComplexity: (map['harmonicComplexity'] as num?)?.toInt(),
      topGenres: rawGenres is List
          ? rawGenres.whereType<String>().toList(growable: false)
          : const <String>[],
      averageBpm: (map['averageBpm'] as num?)?.toInt(),
    );
  }
}

/// Persisted AI Studio synthesis or stem isolation task returned by `/api/v1/studio`.
class StudioTaskModel {
  const StudioTaskModel({
    required this.id,
    required this.taskType,
    required this.status,
    required this.title,
    required this.prompt,
    this.moods = const <String>[],
    this.selectedStems = const <String>[],
    this.sourceTrackId,
    this.bpm = 120,
    this.musicalKey = 'C Minor',
    this.durationSeconds = 60,
    this.coherence = 75,
    this.audioUrl,
    this.mediaId,
    this.artworkUrl,
    this.stems = const <String, String>{},
    this.stemMediaIds = const <String, String>{},
    this.provider = 'unconfigured',
    this.modelVersion = 'none',
    this.errorCode,
    this.errorMessage,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String taskType;
  final String status;
  final String title;
  final String prompt;
  final List<String> moods;
  final List<String> selectedStems;
  final String? sourceTrackId;
  final int bpm;
  final String musicalKey;
  final int durationSeconds;
  final int coherence;
  final String? audioUrl;
  final String? mediaId;
  final String? artworkUrl;
  final Map<String, String> stems;
  final Map<String, String> stemMediaIds;
  final String provider;
  final String modelVersion;
  final String? errorCode;
  final String? errorMessage;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';
  bool get isCancelled => status == 'cancelled';
  bool get isInProgress =>
      status == 'created' || status == 'queued' || status == 'processing_audio';
  bool get hasPlayableAudio =>
      isCompleted && audioUrl != null && audioUrl!.trim().isNotEmpty;
  bool get hasPlayableStems => isCompleted && stems.isNotEmpty;

  String? get resolvedAudioUrl => _resolveMediaUrl(audioUrl);

  TrackModel? toPlayableTrack() {
    final resolved = resolvedAudioUrl;
    if (!isCompleted || resolved == null) return null;
    return TrackModel(
      id: id,
      title: title,
      artistId: 'cadence_ai_studio',
      artistName: 'Cadence AI Studio',
      albumTitle: musicalKey,
      audioUrl: resolved,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
    );
  }

  TrackModel? toPlayableStemTrack(String stemKey) {
    final rawUrl = stems[stemKey];
    final resolved = _resolveMediaUrl(rawUrl);
    if (!isCompleted || resolved == null) return null;
    final label = _stemDisplayName(stemKey);
    return TrackModel(
      id: '${id}_stem_$stemKey',
      title: '$title • $label',
      artistId: 'cadence_ai_studio',
      artistName: 'Cadence Stem Isolation',
      albumTitle: '$bpm BPM • $musicalKey',
      audioUrl: resolved,
      artworkUrl: artworkUrl,
      durationSeconds: durationSeconds,
    );
  }

  static String? _resolveMediaUrl(String? raw) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    if (trimmed.startsWith('/')) {
      return '${ApiConstants.baseUrl}$trimmed';
    }
    return trimmed;
  }

  static String _stemDisplayName(String key) {
    switch (key.toLowerCase()) {
      case 'vocals':
        return 'Vocals';
      case 'drums':
        return 'Drums';
      case 'bass':
        return 'Bass';
      case 'other':
        return 'Synths & Atmos';
      default:
        return key;
    }
  }

  factory StudioTaskModel.fromMap(Map<String, dynamic> map) {
    final rawMoods = map['moods'];
    final rawSelectedStems = map['selectedStems'];
    final rawStems = map['stems'];
    final rawStemMediaIds = map['stemMediaIds'];
    final stems = <String, String>{};
    if (rawStems is Map) {
      for (final entry in rawStems.entries) {
        if (entry.key is String && entry.value is String) {
          stems[entry.key as String] = entry.value as String;
        }
      }
    }
    final stemMediaIds = <String, String>{};
    if (rawStemMediaIds is Map) {
      for (final entry in rawStemMediaIds.entries) {
        if (entry.key is String && entry.value is String) {
          stemMediaIds[entry.key as String] = entry.value as String;
        }
      }
    }

    return StudioTaskModel(
      id: (map['id'] as String?) ?? (map['taskId'] as String?) ?? '',
      taskType: (map['taskType'] as String?) ?? 'studio_synthesis',
      status: (map['status'] as String?) ?? 'failed',
      title: (map['title'] as String?) ?? 'Studio Session',
      prompt: (map['prompt'] as String?) ?? '',
      moods: rawMoods is List
          ? rawMoods.whereType<String>().toList(growable: false)
          : const <String>[],
      selectedStems: rawSelectedStems is List
          ? rawSelectedStems.whereType<String>().toList(growable: false)
          : const <String>[],
      sourceTrackId: map['sourceTrackId'] as String?,
      bpm: (map['bpm'] as num?)?.toInt() ?? 120,
      musicalKey: (map['musicalKey'] as String?) ?? 'C Minor',
      durationSeconds: (map['durationSeconds'] as num?)?.toInt() ?? 60,
      coherence: (map['coherence'] as num?)?.toInt() ?? 75,
      audioUrl: map['audioUrl'] as String?,
      mediaId: map['mediaId'] as String?,
      artworkUrl: map['artworkUrl'] as String?,
      stems: stems,
      stemMediaIds: stemMediaIds,
      provider: (map['provider'] as String?) ?? 'unconfigured',
      modelVersion: (map['modelVersion'] as String?) ?? 'none',
      errorCode: map['errorCode'] as String?,
      errorMessage: map['errorMessage'] as String?,
      createdAt: _parseDate(map['createdAt']),
      updatedAt: _parseDate(map['updatedAt']),
    );
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is String && raw.isNotEmpty) return DateTime.tryParse(raw);
    return null;
  }
}

/// Overview payload returned by `GET /api/v1/studio/overview`.
class StudioOverviewPayload {
  const StudioOverviewPayload({
    this.isAuthenticated = false,
    this.capabilities = const StudioCapabilitiesModel(),
    this.tasteProfile = const StudioTasteProfileModel(),
    this.hiddenGem,
    this.availableTracks = const <TrackModel>[],
    this.recentTasks = const <StudioTaskModel>[],
  });

  final bool isAuthenticated;
  final StudioCapabilitiesModel capabilities;
  final StudioTasteProfileModel tasteProfile;
  final TrackModel? hiddenGem;
  final List<TrackModel> availableTracks;
  final List<StudioTaskModel> recentTasks;

  factory StudioOverviewPayload.fromMap(Map<String, dynamic> map) {
    final rawCaps = map['capabilities'];
    final rawTaste = map['tasteProfile'];
    final rawGem = map['hiddenGem'];
    final rawTracks = map['availableTracks'];
    final rawTasks = map['recentTasks'];

    return StudioOverviewPayload(
      isAuthenticated: (map['isAuthenticated'] as bool?) ?? false,
      capabilities: rawCaps is Map
          ? StudioCapabilitiesModel.fromMap(Map<String, dynamic>.from(rawCaps))
          : const StudioCapabilitiesModel(),
      tasteProfile: rawTaste is Map
          ? StudioTasteProfileModel.fromMap(Map<String, dynamic>.from(rawTaste))
          : const StudioTasteProfileModel(),
      hiddenGem: rawGem is Map
          ? TrackModel.fromMap(Map<String, dynamic>.from(rawGem))
          : null,
      availableTracks: rawTracks is List
          ? rawTracks
                .whereType<Map>()
                .map(
                  (item) => TrackModel.fromMap(Map<String, dynamic>.from(item)),
                )
                .toList(growable: false)
          : const <TrackModel>[],
      recentTasks: rawTasks is List
          ? rawTasks
                .whereType<Map>()
                .map(
                  (item) =>
                      StudioTaskModel.fromMap(Map<String, dynamic>.from(item)),
                )
                .toList(growable: false)
          : const <StudioTaskModel>[],
    );
  }
}
