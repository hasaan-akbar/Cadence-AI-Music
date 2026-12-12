import '../../../shared/exceptions/api_exception.dart';

/// Validated request payload for `POST /api/v1/search/recent`.
class SaveRecentSearchDto {
  const SaveRecentSearchDto({required this.query, this.category = 'all'});

  final String query;
  final String category;

  factory SaveRecentSearchDto.fromJson(Map<String, Object?> json) {
    final rawQuery = json['query'];
    if (rawQuery is! String || rawQuery.trim().isEmpty) {
      throw const BadRequestException(
        'Search query is required.',
        code: 'invalid_search_query',
      );
    }
    final query = rawQuery.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (query.length > 120) {
      throw const BadRequestException(
        'Search query must be at most 120 characters.',
        code: 'invalid_search_query',
      );
    }

    final rawCategory = json['category'];
    final category = (rawCategory is String && rawCategory.trim().isNotEmpty)
        ? rawCategory.trim().toLowerCase()
        : 'all';

    return SaveRecentSearchDto(query: query, category: category);
  }
}
