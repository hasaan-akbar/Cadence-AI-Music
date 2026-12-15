/// Server-side AI Studio task persisted in MongoDB `ai_tasks`
/// (SRS §6.6, §10.1, Screen 04, Screen 45, BR-001, BR-002, BR-011).
class StudioTaskRecord {
  const StudioTaskRecord({
    required this.taskId,
    required this.userId,
    required this.taskType,
    required this.status,
    required this.prompt,
    this.title,
    this.moods = const <String>[],
    this.bpm = 120,
    this.musicalKey = 'C Minor',
    this.durationSeconds = 60,
    this.coherence = 75,
    this.saturation = 68,
    this.spatialStage = 'binaural_3d',
    this.atmosphereSpace = 'ethereal_cathedral',
    this.listeningContext = 'Deep Work',
    this.stemLevels = const <String, double>{},
    this.selectedStems = const <String>[],
    this.sourceTrackId,
    this.externalJobId,
    this.outputAudioUrl,
    this.outputMediaId,
    this.outputArtworkUrl,
    this.outputStems = const <String, String>{},
    this.outputStemMediaIds = const <String, String>{},
    this.provider = 'unconfigured',
    this.modelVersion = 'none',
    this.idempotencyKey,
    this.errorCode,
    this.errorMessage,
    required this.createdAt,
    required this.updatedAt,
    this.expiresAt,
  });

  final String taskId;
  final String userId;

  /// `studio_synthesis` | `stem_isolation`
  final String taskType;

  /// SRS §6.6 states: `created` | `queued` | `processing_audio` | `completed` | `failed` | `cancelled`
  final String status;
  final String prompt;
  final String? title;
  final List<String> moods;
  final int bpm;
  final String musicalKey;
  final int durationSeconds;
  final int coherence;
  final int saturation;
  final String spatialStage;
  final String atmosphereSpace;
  final String listeningContext;
  final Map<String, double> stemLevels;
  final List<String> selectedStems;
  final String? sourceTrackId;
  final String? externalJobId;
  final String? outputAudioUrl;
  final String? outputMediaId;
  final String? outputArtworkUrl;
  final Map<String, String> outputStems;
  final Map<String, String> outputStemMediaIds;
  final String provider;
  final String modelVersion;
  final String? idempotencyKey;
  final String? errorCode;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? expiresAt;

  bool isOwnedBy(String? uid) => uid != null && uid.isNotEmpty && userId == uid;

  bool get isInProgress =>
      status == 'created' || status == 'queued' || status == 'processing_audio';

  StudioTaskRecord copyWith({
    String? status,
    String? title,
    String? externalJobId,
    String? outputAudioUrl,
    String? outputMediaId,
    String? outputArtworkUrl,
    Map<String, String>? outputStems,
    Map<String, String>? outputStemMediaIds,
    String? provider,
    String? modelVersion,
    String? errorCode,
    String? errorMessage,
    DateTime? updatedAt,
  }) {
    return StudioTaskRecord(
      taskId: taskId,
      userId: userId,
      taskType: taskType,
      status: status ?? this.status,
      prompt: prompt,
      title: title ?? this.title,
      moods: moods,
      bpm: bpm,
      musicalKey: musicalKey,
      durationSeconds: durationSeconds,
      coherence: coherence,
      saturation: saturation,
      spatialStage: spatialStage,
      atmosphereSpace: atmosphereSpace,
      listeningContext: listeningContext,
      stemLevels: stemLevels,
      selectedStems: selectedStems,
      sourceTrackId: sourceTrackId,
      externalJobId: externalJobId ?? this.externalJobId,
      outputAudioUrl: outputAudioUrl ?? this.outputAudioUrl,
      outputMediaId: outputMediaId ?? this.outputMediaId,
      outputArtworkUrl: outputArtworkUrl ?? this.outputArtworkUrl,
      outputStems: outputStems ?? this.outputStems,
      outputStemMediaIds: outputStemMediaIds ?? this.outputStemMediaIds,
      provider: provider ?? this.provider,
      modelVersion: modelVersion ?? this.modelVersion,
      idempotencyKey: idempotencyKey,
      errorCode: errorCode ?? this.errorCode,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      expiresAt: expiresAt,
    );
  }

  factory StudioTaskRecord.fromDocument(Map<String, dynamic> doc) {
    final rawParams = doc['parameters'];
    final params = rawParams is Map
        ? Map<String, dynamic>.from(rawParams)
        : const <String, dynamic>{};
    final rawOutput = doc['output'];
    final output = rawOutput is Map
        ? Map<String, dynamic>.from(rawOutput)
        : const <String, dynamic>{};

    return StudioTaskRecord(
      taskId: (doc['taskId'] as String?) ?? '',
      userId: (doc['userId'] as String?) ?? '',
      taskType: (doc['taskType'] as String?) ?? 'studio_synthesis',
      status: (doc['status'] as String?) ?? 'failed',
      prompt: (params['prompt'] as String?) ?? (doc['prompt'] as String?) ?? '',
      title: (output['title'] as String?) ?? (doc['title'] as String?),
      moods: _stringList(params['moods'] ?? doc['moods']),
      bpm: (params['bpm'] as num?)?.toInt() ?? 120,
      musicalKey: (params['musicalKey'] as String?) ?? 'C Minor',
      durationSeconds: (params['durationSeconds'] as num?)?.toInt() ?? 60,
      coherence: (params['coherence'] as num?)?.toInt() ?? 75,
      saturation: (params['saturation'] as num?)?.toInt() ?? 68,
      spatialStage: (params['spatialStage'] as String?) ?? 'binaural_3d',
      atmosphereSpace:
          (params['atmosphereSpace'] as String?) ?? 'ethereal_cathedral',
      listeningContext: (params['listeningContext'] as String?) ?? 'Deep Work',
      stemLevels: _doubleMap(params['stemLevels']),
      selectedStems: _stringList(params['selectedStems']),
      sourceTrackId: params['sourceTrackId'] as String?,
      externalJobId: doc['externalJobId'] as String?,
      outputAudioUrl: output['audioUrl'] as String?,
      outputMediaId: output['mediaId'] as String?,
      outputArtworkUrl: output['artworkUrl'] as String?,
      outputStems: _stringMap(output['stems']),
      outputStemMediaIds: _stringMap(output['stemMediaIds']),
      provider: (doc['provider'] as String?) ?? 'unconfigured',
      modelVersion: (doc['modelVersion'] as String?) ?? 'none',
      idempotencyKey: doc['idempotencyKey'] as String?,
      errorCode: doc['errorCode'] as String?,
      errorMessage: doc['errorMessage'] as String?,
      createdAt: _parseDate(doc['createdAt']) ?? DateTime.now().toUtc(),
      updatedAt: _parseDate(doc['updatedAt']) ?? DateTime.now().toUtc(),
      expiresAt: _parseDate(doc['expiresAt']),
    );
  }

  Map<String, dynamic> toDocument() {
    return <String, dynamic>{
      'taskId': taskId,
      'userId': userId,
      'taskType': taskType,
      'status': status,
      if (title != null) 'title': title,
      'parameters': <String, Object?>{
        'prompt': prompt,
        'moods': moods,
        'bpm': bpm,
        'musicalKey': musicalKey,
        'durationSeconds': durationSeconds,
        'coherence': coherence,
        'saturation': saturation,
        'spatialStage': spatialStage,
        'atmosphereSpace': atmosphereSpace,
        'listeningContext': listeningContext,
        'stemLevels': stemLevels,
        if (selectedStems.isNotEmpty) 'selectedStems': selectedStems,
        if (sourceTrackId != null) 'sourceTrackId': sourceTrackId,
      },
      if (externalJobId != null) 'externalJobId': externalJobId,
      'output': <String, Object?>{
        if (title != null) 'title': title,
        if (outputAudioUrl != null) 'audioUrl': outputAudioUrl,
        if (outputMediaId != null) 'mediaId': outputMediaId,
        if (outputArtworkUrl != null) 'artworkUrl': outputArtworkUrl,
        if (outputStems.isNotEmpty) 'stems': outputStems,
        if (outputStemMediaIds.isNotEmpty) 'stemMediaIds': outputStemMediaIds,
      },
      'provider': provider,
      'modelVersion': modelVersion,
      if (idempotencyKey != null) 'idempotencyKey': idempotencyKey,
      if (errorCode != null) 'errorCode': errorCode,
      if (errorMessage != null) 'errorMessage': errorMessage,
      'createdAt': createdAt.toUtc(),
      'updatedAt': updatedAt.toUtc(),
      if (expiresAt != null) 'expiresAt': expiresAt!.toUtc(),
    };
  }

  Map<String, Object?> toApiJson() {
    return <String, Object?>{
      'id': taskId,
      'taskId': taskId,
      'taskType': taskType,
      'status': status,
      'title': title ?? _fallbackTitle(),
      'prompt': prompt,
      'moods': moods,
      'bpm': bpm,
      'musicalKey': musicalKey,
      'durationSeconds': durationSeconds,
      'coherence': coherence,
      'saturation': saturation,
      'spatialStage': spatialStage,
      'atmosphereSpace': atmosphereSpace,
      'listeningContext': listeningContext,
      'stemLevels': stemLevels,
      'selectedStems': selectedStems,
      'sourceTrackId': sourceTrackId,
      'audioUrl': outputAudioUrl,
      'mediaId': outputMediaId,
      'artworkUrl': outputArtworkUrl,
      'stems': outputStems,
      'stemMediaIds': outputStemMediaIds,
      'provider': provider,
      'modelVersion': modelVersion,
      'errorCode': errorCode,
      'errorMessage': errorMessage,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  String _fallbackTitle() {
    final trimmed = prompt.trim();
    if (trimmed.isEmpty) {
      return taskType == 'stem_isolation' ? 'Stem Isolation' : 'Studio Session';
    }
    final words = trimmed.split(RegExp(r'\s+')).take(4).join(' ');
    return words.length > 42 ? '${words.substring(0, 42)}…' : words;
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const <String>[];
    return raw.whereType<String>().toList(growable: false);
  }

  static Map<String, double> _doubleMap(Object? raw) {
    if (raw is! Map) return const <String, double>{};
    final out = <String, double>{};
    for (final entry in raw.entries) {
      final k = entry.key;
      final v = entry.value;
      if (k is String && v is num) {
        out[k] = v.toDouble();
      }
    }
    return out;
  }

  static Map<String, String> _stringMap(Object? raw) {
    if (raw is! Map) return const <String, String>{};
    final out = <String, String>{};
    for (final entry in raw.entries) {
      final k = entry.key;
      final v = entry.value;
      if (k is String && v is String && v.trim().isNotEmpty) {
        out[k] = v.trim();
      }
    }
    return out;
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is DateTime) return raw.toUtc();
    if (raw is String) return DateTime.tryParse(raw)?.toUtc();
    return null;
  }
}

/// Real taste profile computed strictly from the user's MongoDB listening
/// history and liked tracks (never hardcoded telemetry).
class StudioTasteProfileRecord {
  const StudioTasteProfileRecord({
    required this.hasProfileData,
    required this.sampleCount,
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

  Map<String, Object?> toApiJson() {
    return <String, Object?>{
      'hasProfileData': hasProfileData,
      'sampleCount': sampleCount,
      'melodicDensity': melodicDensity,
      'electronicResonance': electronicResonance,
      'harmonicComplexity': harmonicComplexity,
      'topGenres': topGenres,
      'averageBpm': averageBpm,
    };
  }
}
