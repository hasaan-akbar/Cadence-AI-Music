import '../../../shared/exceptions/api_exception.dart';

/// Supported release category filters for
/// `GET /api/v1/artists/<artistId>/discography`.
enum DiscographyCategoryFilter {
  all('all', 'All'),
  albums('albums', 'Albums'),
  singlesEps('singles_eps', 'EPs & Singles'),
  compilations('compilations', 'Compilations');

  const DiscographyCategoryFilter(this.id, this.label);

  final String id;
  final String label;

  static DiscographyCategoryFilter parse(String? raw) {
    final normalized = raw?.trim().toLowerCase().replaceAll('-', '_');
    if (normalized == null || normalized.isEmpty) {
      return DiscographyCategoryFilter.all;
    }
    for (final value in values) {
      if (value.id == normalized || value.label.toLowerCase() == normalized) {
        return value;
      }
    }
    throw BadRequestException(
      'Unsupported discography filter "$raw".',
      code: 'invalid_discography_filter',
    );
  }
}

/// Supported sorting orders for `GET /api/v1/artists/<artistId>/discography`.
enum DiscographySortOrder {
  latest('latest', 'Latest First'),
  oldest('oldest', 'Oldest First'),
  alphabetical('alphabetical', 'Title (A–Z)'),
  mostTracks('most_tracks', 'Most Tracks');

  const DiscographySortOrder(this.id, this.label);

  final String id;
  final String label;

  static DiscographySortOrder parse(String? raw) {
    final normalized = raw?.trim().toLowerCase().replaceAll('-', '_');
    if (normalized == null || normalized.isEmpty) {
      return DiscographySortOrder.latest;
    }
    for (final value in values) {
      if (value.id == normalized || value.label.toLowerCase() == normalized) {
        return value;
      }
    }
    throw BadRequestException(
      'Unsupported discography sort order "$raw".',
      code: 'invalid_discography_sort',
    );
  }
}

/// Validated query parameters for `GET /api/v1/artists/<artistId>/discography`.
class ArtistDiscographyQueryDto {
  const ArtistDiscographyQueryDto({
    this.category = DiscographyCategoryFilter.all,
    this.sort = DiscographySortOrder.latest,
    this.query,
    this.page = 1,
    this.limit = 20,
  });

  final DiscographyCategoryFilter category;
  final DiscographySortOrder sort;
  final String? query;
  final int page;
  final int limit;

  factory ArtistDiscographyQueryDto.fromQueryParameters(
    Map<String, String> params,
  ) {
    final category = DiscographyCategoryFilter.parse(params['type']);
    final sort = DiscographySortOrder.parse(params['sort']);

    final rawQ = params['q']?.trim();
    final query = (rawQ == null || rawQ.isEmpty) ? null : rawQ;
    if (query != null && query.length > 80) {
      throw const BadRequestException(
        'Search query must be 80 characters or fewer.',
        code: 'invalid_discography_query',
      );
    }

    var page = 1;
    final rawPage = params['page']?.trim();
    if (rawPage != null && rawPage.isNotEmpty) {
      final parsed = int.tryParse(rawPage);
      if (parsed == null || parsed < 1) {
        throw const BadRequestException(
          'page must be a positive integer.',
          code: 'invalid_page',
        );
      }
      page = parsed;
    }

    var limit = 20;
    final rawLimit = params['limit']?.trim();
    if (rawLimit != null && rawLimit.isNotEmpty) {
      final parsed = int.tryParse(rawLimit);
      if (parsed == null || parsed < 1 || parsed > 50) {
        throw const BadRequestException(
          'limit must be an integer between 1 and 50.',
          code: 'invalid_limit',
        );
      }
      limit = parsed;
    }

    return ArtistDiscographyQueryDto(
      category: category,
      sort: sort,
      query: query,
      page: page,
      limit: limit,
    );
  }
}
