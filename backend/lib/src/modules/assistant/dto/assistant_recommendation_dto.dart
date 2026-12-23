import '../../../shared/exceptions/api_exception.dart';
import 'send_assistant_message_dto.dart';

/// Validated request DTO for `POST /api/v1/assistant/recommendations`.
class AssistantRecommendationRequestDto {
  const AssistantRecommendationRequestDto({
    this.seedPrompt,
    this.mood,
    this.genres = const <String>[],
    this.language,
    this.minBpm,
    this.maxBpm,
    this.limit = 6,
    this.page = 1,
    this.context,
  });

  final String? seedPrompt;
  final String? mood;
  final List<String> genres;
  final String? language;
  final int? minBpm;
  final int? maxBpm;
  final int limit;
  final int page;
  final AssistantPlaybackContextDto? context;

  factory AssistantRecommendationRequestDto.fromJson(
    Map<String, dynamic> json, {
    int maxPromptLength = 1000,
    int defaultLimit = 6,
  }) {
    String? seedPrompt;
    final rawSeed = json['seedPrompt'] ?? json['prompt'];
    if (rawSeed != null) {
      if (rawSeed is! String) {
        throw const BadRequestException(
          'seedPrompt must be a string.',
          code: 'invalid_seed_prompt',
        );
      }
      final trimmed = rawSeed.trim();
      if (trimmed.length > maxPromptLength) {
        throw BadRequestException(
          'seedPrompt exceeds maximum length of $maxPromptLength characters.',
          code: 'prompt_too_long',
        );
      }
      if (trimmed.isNotEmpty) {
        seedPrompt = trimmed;
      }
    }

    String? mood;
    final rawMood = json['mood'];
    if (rawMood != null) {
      if (rawMood is! String) {
        throw const BadRequestException(
          'mood must be a string.',
          code: 'invalid_mood',
        );
      }
      final trimmed = rawMood.trim();
      if (trimmed.length > 64) {
        throw const BadRequestException(
          'mood must be at most 64 characters.',
          code: 'invalid_mood',
        );
      }
      if (trimmed.isNotEmpty) {
        mood = trimmed;
      }
    }

    final genres = <String>[];
    final rawGenres = json['genres'];
    if (rawGenres != null) {
      if (rawGenres is! List) {
        throw const BadRequestException(
          'genres must be a list of strings.',
          code: 'invalid_genres',
        );
      }
      for (final item in rawGenres.take(8)) {
        if (item is String && item.trim().isNotEmpty) {
          final clean = item.trim();
          genres.add(clean.length > 48 ? clean.substring(0, 48) : clean);
        }
      }
    }

    String? language;
    final rawLanguage = json['language'];
    if (rawLanguage != null) {
      if (rawLanguage is! String) {
        throw const BadRequestException(
          'language must be a string.',
          code: 'invalid_language',
        );
      }
      final trimmed = rawLanguage.trim();
      if (trimmed.length > 32) {
        throw const BadRequestException(
          'language must be at most 32 characters.',
          code: 'invalid_language',
        );
      }
      if (trimmed.isNotEmpty) {
        language = trimmed;
      }
    }

    int? minBpm;
    final rawMinBpm = json['minBpm'];
    if (rawMinBpm != null) {
      if (rawMinBpm is! num || rawMinBpm < 40 || rawMinBpm > 240) {
        throw const BadRequestException(
          'minBpm must be between 40 and 240.',
          code: 'invalid_bpm_range',
        );
      }
      minBpm = rawMinBpm.round();
    }

    int? maxBpm;
    final rawMaxBpm = json['maxBpm'];
    if (rawMaxBpm != null) {
      if (rawMaxBpm is! num || rawMaxBpm < 40 || rawMaxBpm > 240) {
        throw const BadRequestException(
          'maxBpm must be between 40 and 240.',
          code: 'invalid_bpm_range',
        );
      }
      maxBpm = rawMaxBpm.round();
    }

    if (minBpm != null && maxBpm != null && minBpm > maxBpm) {
      throw const BadRequestException(
        'minBpm cannot be greater than maxBpm.',
        code: 'invalid_bpm_range',
      );
    }

    var limit = defaultLimit;
    final rawLimit = json['limit'];
    if (rawLimit != null) {
      if (rawLimit is! num || rawLimit < 1 || rawLimit > 20) {
        throw const BadRequestException(
          'limit must be an integer between 1 and 20.',
          code: 'invalid_limit',
        );
      }
      limit = rawLimit.round();
    }

    var page = 1;
    final rawPage = json['page'];
    if (rawPage != null) {
      if (rawPage is! num || rawPage < 1 || rawPage > 50) {
        throw const BadRequestException(
          'page must be an integer between 1 and 50.',
          code: 'invalid_page',
        );
      }
      page = rawPage.round();
    }

    AssistantPlaybackContextDto? context;
    final rawContext = json['context'];
    if (rawContext is Map) {
      context = AssistantPlaybackContextDto.fromJson(
        Map<String, dynamic>.from(rawContext),
      );
    }

    return AssistantRecommendationRequestDto(
      seedPrompt: seedPrompt,
      mood: mood,
      genres: List<String>.unmodifiable(genres),
      language: language,
      minBpm: minBpm,
      maxBpm: maxBpm,
      limit: limit,
      page: page,
      context: context,
    );
  }
}
