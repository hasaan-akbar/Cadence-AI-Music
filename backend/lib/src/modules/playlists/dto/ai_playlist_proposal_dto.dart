import '../../../shared/exceptions/api_exception.dart';

/// Supported energy trajectory curves matching Stitch
/// `cadence_ai_ai_playlist_generator` (`Steady Flow`, `Rising Peak`, `Descending`).
enum PlaylistEnergyArc {
  steady('steady', 'Steady Flow'),
  rising('rising', 'Rising Peak'),
  descending('descending', 'Descending');

  const PlaylistEnergyArc(this.apiValue, this.label);

  final String apiValue;
  final String label;

  static PlaylistEnergyArc parse(String? raw) {
    final normalized = raw?.trim().toLowerCase() ?? '';
    switch (normalized) {
      case '':
      case 'steady':
      case 'steady_flow':
        return PlaylistEnergyArc.steady;
      case 'rising':
      case 'rising_peak':
        return PlaylistEnergyArc.rising;
      case 'descending':
      case 'sleep':
      case 'wind_down':
        return PlaylistEnergyArc.descending;
      default:
        throw BadRequestException(
          'Invalid energyArc "$raw". Allowed values: steady, rising, descending.',
          code: 'invalid_energy_arc',
        );
    }
  }
}

/// Validated request payload for `POST /api/v1/playlists/ai-proposals`
/// (SRS Screen 02, Screen 25, FR-PL-04, BR-013, US-12, §11.2).
class AiPlaylistProposalDto {
  const AiPlaylistProposalDto({
    required this.prompt,
    required this.mood,
    this.secondaryMoods = const <String>[],
    this.targetDurationMinutes = 60,
    this.targetTrackCount,
    this.energyArc = PlaylistEnergyArc.steady,
    this.noveltyRatio = 70,
    this.losslessOnly = false,
    this.instrumentalOnly = false,
    this.includeLikedArtists = false,
    this.customStemsOnly = false,
    this.targetBpm,
    this.harmonicSaturation,
    this.spatialMode,
    this.atmosphereSpace,
    this.listeningContext,
  });

  static const Set<String> allowedMoods = <String>{
    'focus',
    'chill',
    'energetic',
    'melancholic',
    'workout',
    'late night',
    'ambient',
    'uplifting',
  };

  static const Set<String> allowedSpatialModes = <String>{
    'binaural_3d',
    'nearfield_studio',
  };

  static const Set<String> allowedAtmosphereSpaces = <String>{
    'ethereal_cathedral',
    'punchy_drum_room',
  };

  final String prompt;
  final String mood;
  final List<String> secondaryMoods;
  final int targetDurationMinutes;
  final int? targetTrackCount;
  final PlaylistEnergyArc energyArc;
  final int noveltyRatio; // 0 = all familiar/liked anchors, 100 = all discovery
  final bool losslessOnly;
  final bool instrumentalOnly;
  final bool includeLikedArtists;
  final bool customStemsOnly;
  final int? targetBpm;
  final int? harmonicSaturation;
  final String? spatialMode;
  final String? atmosphereSpace;
  final String? listeningContext;

  int get resolvedTargetTrackCount {
    if (targetTrackCount != null) return targetTrackCount!;
    // Approximate ~3.75 min average track length, bounded 3..40.
    return (targetDurationMinutes / 3.75).round().clamp(3, 40);
  }

  factory AiPlaylistProposalDto.fromJson(
    Map<String, dynamic> json, {
    int maxPromptLength = 400,
  }) {
    final rawPrompt = json['prompt']?.toString().trim() ?? '';
    if (rawPrompt.isEmpty) {
      throw const BadRequestException(
        'Please describe the mood, genre, or vibe for your playlist.',
        code: 'empty_prompt',
      );
    }
    if (rawPrompt.length < 3) {
      throw const BadRequestException(
        'Prompt must be at least 3 characters long.',
        code: 'prompt_too_short',
      );
    }
    if (rawPrompt.length > maxPromptLength) {
      throw BadRequestException(
        'Prompt must be $maxPromptLength characters or fewer.',
        code: 'prompt_too_long',
      );
    }

    final rawMood = json['mood']?.toString().trim() ?? 'Focus';
    final normalizedMood = rawMood.toLowerCase();
    if (!allowedMoods.contains(normalizedMood)) {
      throw BadRequestException(
        'Unsupported mood "$rawMood". Allowed moods: ${allowedMoods.join(', ')}.',
        code: 'invalid_mood',
      );
    }

    final rawDuration = json['targetDurationMinutes'];
    var durationMinutes = 60;
    if (rawDuration != null) {
      if (rawDuration is! num) {
        throw const BadRequestException(
          'targetDurationMinutes must be an integer between 10 and 180.',
          code: 'invalid_duration',
        );
      }
      durationMinutes = rawDuration.round();
      if (durationMinutes < 10 || durationMinutes > 180) {
        throw const BadRequestException(
          'targetDurationMinutes must be between 10 and 180 minutes.',
          code: 'invalid_duration',
        );
      }
    }

    int? targetTrackCount;
    final rawCount = json['targetTrackCount'];
    if (rawCount != null) {
      if (rawCount is! num) {
        throw const BadRequestException(
          'targetTrackCount must be an integer between 3 and 40.',
          code: 'invalid_track_count',
        );
      }
      targetTrackCount = rawCount.round();
      if (targetTrackCount < 3 || targetTrackCount > 40) {
        throw const BadRequestException(
          'targetTrackCount must be between 3 and 40 tracks.',
          code: 'invalid_track_count',
        );
      }
    }

    final energyArc = PlaylistEnergyArc.parse(json['energyArc']?.toString());

    var noveltyRatio = 70;
    final rawNovelty = json['noveltyRatio'];
    if (rawNovelty != null) {
      if (rawNovelty is! num) {
        throw const BadRequestException(
          'noveltyRatio must be an integer between 0 and 100.',
          code: 'invalid_novelty_ratio',
        );
      }
      noveltyRatio = rawNovelty.round();
      if (noveltyRatio < 0 || noveltyRatio > 100) {
        throw const BadRequestException(
          'noveltyRatio must be between 0 and 100.',
          code: 'invalid_novelty_ratio',
        );
      }
    }

    int? targetBpm;
    final rawBpm = json['targetBpm'];
    if (rawBpm != null) {
      if (rawBpm is! num) {
        throw const BadRequestException(
          'targetBpm must be an integer between 40 and 220.',
          code: 'invalid_bpm',
        );
      }
      targetBpm = rawBpm.round();
      if (targetBpm < 40 || targetBpm > 220) {
        throw const BadRequestException(
          'targetBpm must be between 40 and 220.',
          code: 'invalid_bpm',
        );
      }
    }

    final secondaryMoods = <String>[];
    final seenSecondary = <String>{normalizedMood};
    final rawSecondary = json['secondaryMoods'];
    if (rawSecondary != null) {
      if (rawSecondary is! List) {
        throw const BadRequestException(
          'secondaryMoods must be a list of supported mood names.',
          code: 'invalid_secondary_moods',
        );
      }
      if (rawSecondary.length > 5) {
        throw const BadRequestException(
          'secondaryMoods may contain at most 5 blended moods.',
          code: 'invalid_secondary_moods',
        );
      }
      for (final item in rawSecondary) {
        final candidate = item?.toString().trim().toLowerCase() ?? '';
        if (!allowedMoods.contains(candidate)) {
          throw BadRequestException(
            'Unsupported secondary mood "$item". Allowed moods: ${allowedMoods.join(', ')}.',
            code: 'invalid_secondary_moods',
          );
        }
        if (seenSecondary.add(candidate)) {
          secondaryMoods.add(_titleCase(candidate));
        }
      }
    }

    int? harmonicSaturation;
    final rawSaturation = json['harmonicSaturation'];
    if (rawSaturation != null) {
      if (rawSaturation is! num) {
        throw const BadRequestException(
          'harmonicSaturation must be an integer between 0 and 100.',
          code: 'invalid_harmonic_saturation',
        );
      }
      harmonicSaturation = rawSaturation.round();
      if (harmonicSaturation < 0 || harmonicSaturation > 100) {
        throw const BadRequestException(
          'harmonicSaturation must be between 0 and 100.',
          code: 'invalid_harmonic_saturation',
        );
      }
    }

    String? spatialMode;
    final rawSpatial = json['spatialMode']?.toString().trim().toLowerCase();
    if (rawSpatial != null && rawSpatial.isNotEmpty) {
      if (!allowedSpatialModes.contains(rawSpatial)) {
        throw BadRequestException(
          'Invalid spatialMode "$rawSpatial". Allowed values: ${allowedSpatialModes.join(', ')}.',
          code: 'invalid_spatial_mode',
        );
      }
      spatialMode = rawSpatial;
    }

    String? atmosphereSpace;
    final rawAtmosphere = json['atmosphereSpace']
        ?.toString()
        .trim()
        .toLowerCase();
    if (rawAtmosphere != null && rawAtmosphere.isNotEmpty) {
      if (!allowedAtmosphereSpaces.contains(rawAtmosphere)) {
        throw BadRequestException(
          'Invalid atmosphereSpace "$rawAtmosphere". Allowed values: ${allowedAtmosphereSpaces.join(', ')}.',
          code: 'invalid_atmosphere_space',
        );
      }
      atmosphereSpace = rawAtmosphere;
    }

    String? listeningContext;
    final rawContext = json['listeningContext']?.toString().trim();
    if (rawContext != null && rawContext.isNotEmpty) {
      if (rawContext.length > 64) {
        throw const BadRequestException(
          'listeningContext must be 64 characters or fewer.',
          code: 'invalid_listening_context',
        );
      }
      listeningContext = rawContext;
    }

    return AiPlaylistProposalDto(
      prompt: rawPrompt,
      mood: _titleCase(normalizedMood),
      secondaryMoods: secondaryMoods,
      targetDurationMinutes: durationMinutes,
      targetTrackCount: targetTrackCount,
      energyArc: energyArc,
      noveltyRatio: noveltyRatio,
      losslessOnly: _parseBool(json['losslessOnly'], field: 'losslessOnly'),
      instrumentalOnly: _parseBool(
        json['instrumentalOnly'],
        field: 'instrumentalOnly',
      ),
      includeLikedArtists: _parseBool(
        json['includeLikedArtists'],
        field: 'includeLikedArtists',
      ),
      customStemsOnly: _parseBool(
        json['customStemsOnly'],
        field: 'customStemsOnly',
      ),
      targetBpm: targetBpm,
      harmonicSaturation: harmonicSaturation,
      spatialMode: spatialMode,
      atmosphereSpace: atmosphereSpace,
      listeningContext: listeningContext,
    );
  }

  static bool _parseBool(Object? raw, {required String field}) {
    if (raw == null) return false;
    if (raw is bool) return raw;
    throw BadRequestException(
      '$field must be a boolean.',
      code: 'invalid_boolean_option',
    );
  }

  static String _titleCase(String input) {
    return input
        .split(' ')
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }
}
