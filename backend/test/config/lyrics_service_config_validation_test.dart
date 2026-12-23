import 'package:cadence_ai_backend/backend.dart';
import 'package:test/test.dart';

AppConfig _buildConfig({
  String environment = 'production',
  String lyricsBaseUrl = '',
  String lyricsApiKey = '',
  int lyricsTimeoutSeconds = 12,
}) {
  return AppConfig(
    environment: environment,
    host: '0.0.0.0',
    port: 8080,
    mongodbUri: environment == 'production'
        ? 'mongodb+srv://user:pass@cluster.example.mongodb.net/?retryWrites=true'
        : 'mongodb://127.0.0.1:27017',
    mongodbDatabase: environment == 'production'
        ? 'cadence_prod'
        : 'cadence_music',
    gridFsBucketName: 'cadence_media',
    security: const SecurityConfig(
      jwtSecret: 'prod_jwt_secret_at_least_32_characters_long_0123456789',
      accessTokenExpiry: '15m',
      refreshTokenExpiry: '30d',
      corsAllowedOrigins: <String>[],
    ),
    email: const EmailConfig(
      host: '',
      port: 587,
      username: '',
      password: '',
      fromAddress: '',
    ),
    lyricsService: LyricsServiceConfig(
      baseUrl: lyricsBaseUrl,
      apiKey: lyricsApiKey,
      timeoutSeconds: lyricsTimeoutSeconds,
    ),
  );
}

void main() {
  group('TD-03: AppConfig.validateForStartup() Lyrics Service Validation', () {
    test('allows production startup when LYRICS_SERVICE_BASE_URL is absent (optional integration)', () {
      final config = _buildConfig(
        environment: 'production',
        lyricsBaseUrl: '',
        lyricsApiKey: '',
      );
      expect(() => config.validateForStartup(), returnsNormally);
    });

    test('fails production startup when LYRICS_SERVICE_BASE_URL is set without LYRICS_SERVICE_API_KEY', () {
      final config = _buildConfig(
        environment: 'production',
        lyricsBaseUrl: 'https://lyrics.cadence.example.com',
        lyricsApiKey: '',
      );
      expect(
        () => config.validateForStartup(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('LYRICS_SERVICE_API_KEY'),
          ),
        ),
      );
    });

    test('allows production startup when API key is set without URL (optional policy preserved)', () {
      final config = _buildConfig(
        environment: 'production',
        lyricsBaseUrl: '',
        lyricsApiKey: 'some-internal-secret-at-least-32-chars-0123456',
      );
      expect(() => config.validateForStartup(), returnsNormally);
    });

    test('passes production startup when both HTTPS URL and API key are configured', () {
      final config = _buildConfig(
        environment: 'production',
        lyricsBaseUrl: 'https://lyrics.cadence.example.com',
        lyricsApiKey: 'prod-internal-secret-at-least-32-chars-0123456',
      );
      expect(() => config.validateForStartup(), returnsNormally);
    });

    test('rejects insecure HTTP LYRICS_SERVICE_BASE_URL in production', () {
      final config = _buildConfig(
        environment: 'production',
        lyricsBaseUrl: 'http://lyrics.cadence.example.com',
        lyricsApiKey: 'prod-internal-secret-at-least-32-chars-0123456',
      );
      expect(
        () => config.validateForStartup(),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('LYRICS_SERVICE_BASE_URL'),
          ),
        ),
      );
    });

    test('allows local development HTTP URL without API key', () {
      final config = _buildConfig(
        environment: 'development',
        lyricsBaseUrl: 'http://127.0.0.1:8001',
        lyricsApiKey: '',
      );
      expect(() => config.validateForStartup(), returnsNormally);
    });
  });
}
