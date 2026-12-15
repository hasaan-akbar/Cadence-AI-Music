import '../../../shared/exceptions/api_exception.dart';

/// Validated input DTO for `POST /api/v1/studio/synthesize`.
class SynthesizeStudioDto {
  const SynthesizeStudioDto({
    required this.prompt,
    this.moods = const <String>[],
    this.bpm = 120,
    this.musicalKey = 'C Minor',
    this.durationSeconds = 60,
    this.coherence = 75,
    this.saturation = 68,
    this.spatialStage = 'binaural_3d',
    this.atmosphereSpace = 'ethereal_cathedral',
    this.listeningContext = 'Deep Work',
    this.stemLevels = const <String, double>{
      'vocals': 1.0,
      'drums': 1.0,
      'bass': 1.0,
      'other': 1.0,
    },
    this.idempotencyKey,
  });

  static const int minPromptLength = 3;
  static const int maxPromptLength = 280;
  static const Set<String> allowedMoods = <String>{
    'Energetic',
    'Melancholic',
    'Deep Focus',
    'Euphoric',
    'Ambient Chill',
    'Dark Synth',
  };
  static const Set<String> allowedKeys = <String>{
    'C Minor',
    'A Minor',
    'D Minor',
    'F# Minor',
    'G Major',
    'C Major',
    'E Minor',
  };
  static const Set<String> allowedSpatialStages = <String>{
    'binaural_3d',
    'nearfield_studio',
  };
  static const Set<String> allowedAtmospheres = <String>{
    'ethereal_cathedral',
    'punchy_drum_room',
  };

  final String prompt;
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
  final String? idempotencyKey;

  factory SynthesizeStudioDto.fromJson(
    Map<String, dynamic> json, {
    String? headerIdempotencyKey,
  }) {
    final rawPrompt = (json['prompt'] as String?)?.trim() ?? '';
    if (rawPrompt.length < minPromptLength) {
      throw const BadRequestException(
        'Studio prompt must be at least 3 characters long.',
      );
    }
    if (rawPrompt.length > maxPromptLength) {
      throw const BadRequestException(
        'Studio prompt cannot exceed 280 characters.',
      );
    }

    final bpm = (json['bpm'] as num?)?.toInt() ?? 120;
    if (bpm < 60 || bpm > 200) {
      throw const BadRequestException('bpm must be between 60 and 200.');
    }

    final durationSeconds = (json['durationSeconds'] as num?)?.toInt() ?? 60;
    if (durationSeconds < 15 || durationSeconds > 300) {
      throw const BadRequestException(
        'durationSeconds must be between 15 and 300.',
      );
    }

    final coherence = (json['coherence'] as num?)?.toInt() ?? 75;
    if (coherence < 0 || coherence > 100) {
      throw const BadRequestException('coherence must be between 0 and 100.');
    }

    final saturation = (json['saturation'] as num?)?.toInt() ?? 68;
    if (saturation < 0 || saturation > 100) {
      throw const BadRequestException('saturation must be between 0 and 100.');
    }

    final rawSpatial = (json['spatialStage'] as String?)?.trim();
    final spatialStage = (rawSpatial == null || rawSpatial.isEmpty)
        ? 'binaural_3d'
        : rawSpatial;
    if (!allowedSpatialStages.contains(spatialStage)) {
      throw BadRequestException(
        'Unsupported spatialStage "$spatialStage". Supported: ${allowedSpatialStages.join(', ')}.',
      );
    }

    final rawAtmosphere = (json['atmosphereSpace'] as String?)?.trim();
    final atmosphereSpace = (rawAtmosphere == null || rawAtmosphere.isEmpty)
        ? 'ethereal_cathedral'
        : rawAtmosphere;
    if (!allowedAtmospheres.contains(atmosphereSpace)) {
      throw BadRequestException(
        'Unsupported atmosphereSpace "$atmosphereSpace". Supported: ${allowedAtmospheres.join(', ')}.',
      );
    }

    final rawContext = (json['listeningContext'] as String?)?.trim();
    final listeningContext = (rawContext == null || rawContext.isEmpty)
        ? 'Deep Work'
        : rawContext;
    if (listeningContext.length > 64) {
      throw const BadRequestException(
        'listeningContext cannot exceed 64 characters.',
      );
    }

    final musicalKey = (json['musicalKey'] as String?)?.trim();
    final resolvedKey = (musicalKey == null || musicalKey.isEmpty)
        ? 'C Minor'
        : musicalKey;
    if (!allowedKeys.contains(resolvedKey)) {
      throw BadRequestException(
        'Unsupported musicalKey "$resolvedKey". Supported keys: ${allowedKeys.join(', ')}.',
      );
    }

    final rawMoods = json['moods'];
    final moods = <String>[];
    if (rawMoods is List) {
      for (final item in rawMoods) {
        if (item is String && item.trim().isNotEmpty) {
          final trimmed = item.trim();
          if (!allowedMoods.contains(trimmed)) {
            throw BadRequestException(
              'Unsupported mood "$trimmed". Supported moods: ${allowedMoods.join(', ')}.',
            );
          }
          if (!moods.contains(trimmed)) {
            moods.add(trimmed);
          }
        }
      }
    }

    final stemLevels = <String, double>{
      'vocals': _readStemLevel(json, 'vocals', 'vocalsVolume'),
      'drums': _readStemLevel(json, 'drums', 'drumsVolume'),
      'bass': _readStemLevel(json, 'bass', 'bassVolume'),
      'other': _readStemLevel(json, 'other', 'otherVolume'),
    };

    final rawKey =
        headerIdempotencyKey ?? (json['idempotencyKey'] as String?)?.trim();
    final idempotencyKey = (rawKey != null && rawKey.isNotEmpty)
        ? rawKey
        : null;
    if (idempotencyKey != null && idempotencyKey.length > 128) {
      throw const BadRequestException(
        'idempotencyKey cannot exceed 128 characters.',
      );
    }

    return SynthesizeStudioDto(
      prompt: rawPrompt,
      moods: moods,
      bpm: bpm,
      musicalKey: resolvedKey,
      durationSeconds: durationSeconds,
      coherence: coherence,
      saturation: saturation,
      spatialStage: spatialStage,
      atmosphereSpace: atmosphereSpace,
      listeningContext: listeningContext,
      stemLevels: stemLevels,
      idempotencyKey: idempotencyKey,
    );
  }

  static double _readStemLevel(
    Map<String, dynamic> json,
    String stemKey,
    String legacyField,
  ) {
    final rawMap = json['stemLevels'];
    Object? rawValue;
    if (rawMap is Map && rawMap.containsKey(stemKey)) {
      rawValue = rawMap[stemKey];
    } else if (json.containsKey(legacyField)) {
      rawValue = json[legacyField];
    }
    if (rawValue == null) return 1.0;
    if (rawValue is! num) {
      throw BadRequestException('Stem level "$stemKey" must be numeric.');
    }
    final value = rawValue.toDouble();
    if (value < 0.0 || value > 1.0) {
      throw BadRequestException(
        'Stem level "$stemKey" must be between 0.0 and 1.0.',
      );
    }
    return value;
  }
}

/// Validated input DTO for `POST /api/v1/studio/stems`.
///
/// Supports isolating stems from a verified catalog track (`trackId`) OR
/// generating prompt-driven stems (`prompt`) with validated stem channels.
class IsolateStemsDto {
  const IsolateStemsDto({
    this.trackId,
    this.prompt,
    this.selectedStems = const <String>['vocals', 'drums', 'bass', 'other'],
    this.bpm = 120,
    this.musicalKey = 'C Minor',
    this.durationSeconds = 60,
    this.coherence = 80,
    this.stemLevels = const <String, double>{
      'vocals': 1.0,
      'drums': 1.0,
      'bass': 1.0,
      'other': 1.0,
    },
    this.idempotencyKey,
  });

  static const Set<String> allowedStems = <String>{
    'vocals',
    'drums',
    'bass',
    'other',
  };

  final String? trackId;
  final String? prompt;
  final List<String> selectedStems;
  final int bpm;
  final String musicalKey;
  final int durationSeconds;
  final int coherence;
  final Map<String, double> stemLevels;
  final String? idempotencyKey;

  factory IsolateStemsDto.fromJson(
    Map<String, dynamic> json, {
    String? headerIdempotencyKey,
  }) {
    final rawTrackId = (json['trackId'] as String?)?.trim();
    final trackId = (rawTrackId != null && rawTrackId.isNotEmpty)
        ? rawTrackId
        : null;
    final rawPrompt = (json['prompt'] as String?)?.trim();
    final prompt = (rawPrompt != null && rawPrompt.isNotEmpty)
        ? rawPrompt
        : null;

    if (trackId == null && prompt == null) {
      throw const BadRequestException(
        'Either trackId or a stem generation prompt is required.',
      );
    }
    if (prompt != null &&
        (prompt.length < SynthesizeStudioDto.minPromptLength ||
            prompt.length > 300)) {
      throw const BadRequestException(
        'Stem prompt must be between 3 and 300 characters.',
      );
    }

    final bpm = (json['bpm'] as num?)?.toInt() ?? 120;
    if (bpm < 60 || bpm > 200) {
      throw const BadRequestException('bpm must be between 60 and 200.');
    }

    final durationSeconds = (json['durationSeconds'] as num?)?.toInt() ?? 60;
    if (durationSeconds < 15 || durationSeconds > 300) {
      throw const BadRequestException(
        'durationSeconds must be between 15 and 300.',
      );
    }

    final coherence = (json['coherence'] as num?)?.toInt() ?? 80;
    if (coherence < 0 || coherence > 100) {
      throw const BadRequestException('coherence must be between 0 and 100.');
    }

    final musicalKey = (json['musicalKey'] as String?)?.trim();
    final resolvedKey = (musicalKey == null || musicalKey.isEmpty)
        ? 'C Minor'
        : musicalKey;
    if (!SynthesizeStudioDto.allowedKeys.contains(resolvedKey)) {
      throw BadRequestException('Unsupported musicalKey "$resolvedKey".');
    }

    final rawStems = json['selectedStems'] ?? json['stems'];
    final selectedStems = <String>[];
    if (rawStems is List) {
      for (final item in rawStems) {
        if (item is String && item.trim().isNotEmpty) {
          final normalized = item.trim().toLowerCase();
          if (!allowedStems.contains(normalized)) {
            throw BadRequestException(
              'Unsupported stem "$normalized". Supported stems: ${allowedStems.join(', ')}.',
            );
          }
          if (!selectedStems.contains(normalized)) {
            selectedStems.add(normalized);
          }
        }
      }
    }
    if (selectedStems.isEmpty) {
      selectedStems.addAll(const <String>['vocals', 'drums', 'bass', 'other']);
    }

    final stemLevels = <String, double>{
      'vocals': SynthesizeStudioDto._readStemLevel(
        json,
        'vocals',
        'vocalsVolume',
      ),
      'drums': SynthesizeStudioDto._readStemLevel(json, 'drums', 'drumsVolume'),
      'bass': SynthesizeStudioDto._readStemLevel(json, 'bass', 'bassVolume'),
      'other': SynthesizeStudioDto._readStemLevel(json, 'other', 'otherVolume'),
    };

    final rawKey =
        headerIdempotencyKey ?? (json['idempotencyKey'] as String?)?.trim();
    final idempotencyKey = (rawKey != null && rawKey.isNotEmpty)
        ? rawKey
        : null;
    if (idempotencyKey != null && idempotencyKey.length > 128) {
      throw const BadRequestException(
        'idempotencyKey cannot exceed 128 characters.',
      );
    }

    return IsolateStemsDto(
      trackId: trackId,
      prompt: prompt,
      selectedStems: selectedStems,
      bpm: bpm,
      musicalKey: resolvedKey,
      durationSeconds: durationSeconds,
      coherence: coherence,
      stemLevels: stemLevels,
      idempotencyKey: idempotencyKey,
    );
  }
}
