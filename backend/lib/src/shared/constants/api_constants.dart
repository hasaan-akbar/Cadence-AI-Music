/// Shared HTTP and REST API constants for the Cadence AI backend.
abstract final class BackendApiConstants {
  static const String apiPrefix = '/api/v1';
  static const String jsonContentType = 'application/json; charset=utf-8';
  static const String authorizationHeader = 'authorization';
  static const String bearerPrefix = 'Bearer ';
  static const int defaultPageSize = 20;
  static const int maxPageSize = 100;
}
