/// Configuration constants for the external Python AI service and REST APIs.
abstract final class ApiConstants {
  static const String baseUrl = String.fromEnvironment(
    'CADENCE_API_BASE_URL',
    defaultValue: 'https://api.cadence-ai.local/v1',
  );
  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 30);
  static const String contentTypeJson = 'application/json';
  static const String acceptHeader = 'Accept';
  static const String authorizationHeader = 'Authorization';
}
