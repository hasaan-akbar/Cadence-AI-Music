import '../../../shared/exceptions/api_exception.dart';

/// Validated query parameters for `GET /api/v1/radio/stations`.
class RadioStationsQueryDto {
  const RadioStationsQueryDto({
    this.category = 'all',
    this.query = '',
    this.limit = 50,
  });

  static const Set<String> allowedCategories = <String>{
    'all',
    'curated',
    'artist_radio',
    'focus',
    'generative',
    'custom',
  };

  final String category;
  final String query;
  final int limit;

  factory RadioStationsQueryDto.fromQueryParameters(
    Map<String, String> params,
  ) {
    final rawCat = (params['category'] ?? 'all').trim().toLowerCase();
    final category = rawCat.isEmpty ? 'all' : rawCat;
    if (!allowedCategories.contains(category)) {
      throw BadRequestException(
        'Invalid radio category "$rawCat". Allowed: ${allowedCategories.join(', ')}.',
        code: 'invalid_radio_category',
      );
    }

    final query = (params['q'] ?? '').trim();
    if (query.length > 100) {
      throw const BadRequestException(
        'Search query must be 100 characters or fewer.',
      );
    }

    var limit = 50;
    final rawLimit = params['limit']?.trim();
    if (rawLimit != null && rawLimit.isNotEmpty) {
      final parsed = int.tryParse(rawLimit);
      if (parsed == null || parsed < 1 || parsed > 100) {
        throw const BadRequestException('limit must be between 1 and 100.');
      }
      limit = parsed;
    }

    return RadioStationsQueryDto(
      category: category,
      query: query,
      limit: limit,
    );
  }
}

/// Validated request body for `POST /api/v1/radio/stations` (custom prompt
/// station creation, SRS Screen 03, BR-001).
class CreateCustomStationDto {
  const CreateCustomStationDto({
    required this.prompt,
    this.name,
    this.noveltyRatio = 68,
    this.minBpm = 90,
    this.maxBpm = 130,
  });

  final String prompt;
  final String? name;
  final int noveltyRatio;
  final int minBpm;
  final int maxBpm;

  factory CreateCustomStationDto.fromJson(Map<String, dynamic> json) {
    final rawPrompt =
        (json['prompt'] ?? json['seedPrompt'])?.toString().trim() ?? '';
    if (rawPrompt.isEmpty) {
      throw const BadRequestException(
        'Describe the sound or mood for your custom radio station.',
        code: 'empty_prompt',
      );
    }
    if (rawPrompt.length < 3) {
      throw const BadRequestException(
        'Station prompt must be at least 3 characters long.',
        code: 'prompt_too_short',
      );
    }
    if (rawPrompt.length > 300) {
      throw const BadRequestException(
        'Station prompt must be 300 characters or fewer.',
        code: 'prompt_too_long',
      );
    }

    final rawName = json['name']?.toString().trim();
    final name = (rawName != null && rawName.isNotEmpty) ? rawName : null;
    if (name != null && name.length > 80) {
      throw const BadRequestException(
        'Station name must be 80 characters or fewer.',
      );
    }

    var noveltyRatio = 68;
    final rawNovelty = json['noveltyRatio'];
    if (rawNovelty != null) {
      if (rawNovelty is! num) {
        throw const BadRequestException(
          'noveltyRatio must be an integer between 0 and 100.',
        );
      }
      noveltyRatio = rawNovelty.round();
      if (noveltyRatio < 0 || noveltyRatio > 100) {
        throw const BadRequestException(
          'noveltyRatio must be between 0 and 100.',
        );
      }
    }

    var minBpm = 90;
    final rawMin = json['minBpm'];
    if (rawMin != null) {
      if (rawMin is! num) {
        throw const BadRequestException(
          'minBpm must be an integer between 40 and 220.',
        );
      }
      minBpm = rawMin.round();
      if (minBpm < 40 || minBpm > 220) {
        throw const BadRequestException('minBpm must be between 40 and 220.');
      }
    }

    var maxBpm = 130;
    final rawMax = json['maxBpm'];
    if (rawMax != null) {
      if (rawMax is! num) {
        throw const BadRequestException(
          'maxBpm must be an integer between 40 and 220.',
        );
      }
      maxBpm = rawMax.round();
      if (maxBpm < 40 || maxBpm > 220) {
        throw const BadRequestException('maxBpm must be between 40 and 220.');
      }
    }

    if (minBpm > maxBpm) {
      throw const BadRequestException(
        'minBpm cannot be greater than maxBpm.',
        code: 'invalid_bpm_range',
      );
    }

    return CreateCustomStationDto(
      prompt: rawPrompt,
      name: name,
      noveltyRatio: noveltyRatio,
      minBpm: minBpm,
      maxBpm: maxBpm,
    );
  }
}
