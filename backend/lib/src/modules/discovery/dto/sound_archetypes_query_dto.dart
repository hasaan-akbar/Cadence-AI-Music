import '../../../shared/exceptions/api_exception.dart';

/// Validated query parameters for `GET /api/v1/discovery/archetypes`.
class SoundArchetypesQueryDto {
  const SoundArchetypesQueryDto({this.tag, this.limit = 12});

  final String? tag;
  final int limit;

  factory SoundArchetypesQueryDto.fromQueryParameters(
    Map<String, String> params,
  ) {
    final rawTag = params['tag']?.trim();
    final tag =
        (rawTag == null || rawTag.isEmpty || rawTag.toLowerCase() == 'all')
        ? null
        : rawTag;
    if (tag != null && tag.length > 50) {
      throw const BadRequestException(
        'tag filter must be 50 characters or fewer.',
        code: 'invalid_archetype_tag',
      );
    }

    var limit = 12;
    final rawLimit = params['limit']?.trim();
    if (rawLimit != null && rawLimit.isNotEmpty) {
      final parsed = int.tryParse(rawLimit);
      if (parsed == null || parsed < 1 || parsed > 30) {
        throw const BadRequestException(
          'limit must be an integer between 1 and 30.',
          code: 'invalid_limit',
        );
      }
      limit = parsed;
    }

    return SoundArchetypesQueryDto(tag: tag, limit: limit);
  }
}
