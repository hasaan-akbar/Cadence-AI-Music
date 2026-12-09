/// Generic container for paginated database or API query results.
class PaginatedResult<T> {
  const PaginatedResult({
    required this.items,
    this.nextCursor,
    this.hasMore = false,
  });

  final List<T> items;
  final String? nextCursor;
  final bool hasMore;
}
