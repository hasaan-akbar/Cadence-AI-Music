import 'package:cadence_ai/core/config/app_environment.dart';
import 'package:cadence_ai/core/network/api_client.dart';
import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/services/connectivity_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Phase 8.1: Flutter environment separation & transport safety', () {
    test('separates development and production default endpoints cleanly', () {
      final devUrl = AppEnvironmentConfig.resolveBaseUrl(
        environment: AppEnvironment.development,
      );
      final prodUrl = AppEnvironmentConfig.resolveBaseUrl(
        environment: AppEnvironment.production,
      );

      expect(devUrl, 'http://127.0.0.1:8080');
      expect(prodUrl, startsWith('https://'));
      expect(
        AppEnvironmentConfig.isLocalOrPrivateHost(Uri.parse(prodUrl).host),
        isFalse,
      );
    });

    test('blocks localhost, private LAN IPs, and HTTP in production', () {
      const invalidProdUrls = <String>[
        'http://cadence-ai-music.onrender.com',
        'https://localhost:8080',
        'https://127.0.0.1:8080',
        'https://10.0.2.2:8080',
        'https://192.168.1.50:8080',
        'https://172.16.0.10:8080',
        'https://backend.local',
      ];

      for (final url in invalidProdUrls) {
        expect(
          AppEnvironmentConfig.validateBaseUrl(
            url,
            environment: AppEnvironment.production,
          ),
          isNotNull,
          reason: 'Expected $url to be rejected in production',
        );
      }

      expect(
        AppEnvironmentConfig.validateBaseUrl(
          'https://api.cadence-music.example.com',
          environment: AppEnvironment.production,
        ),
        isNull,
      );
    });

    test(
      'ApiClient refuses insecure HTTP requests in production mode',
      () async {
        final client = ApiClient(
          baseUrl: 'http://127.0.0.1:8080',
          environment: AppEnvironment.production,
        );
        addTearDown(client.close);

        await expectLater(
          () => client.get('/api/v1/health'),
          throwsA(
            isA<NetworkException>()
                .having((e) => e.code, 'code', 'insecure_transport')
                .having((e) => e.retryable, 'retryable', isFalse),
          ),
        );
      },
    );

    test('ConnectivityService defaults to non-local AppEnvironmentConfig.connectivityHost', () async {
      String? probedHost;
      final connectivity = ConnectivityService(
        lookupOverride: (host) async {
          probedHost = host;
          return true;
        },
      );
      addTearDown(connectivity.dispose);

      final online = await connectivity.checkAndNotify();
      expect(online, isTrue);
      expect(probedHost, AppEnvironmentConfig.connectivityHost);
      expect(AppEnvironmentConfig.isLocalOrPrivateHost(probedHost!), isFalse);
    });
  });
}
