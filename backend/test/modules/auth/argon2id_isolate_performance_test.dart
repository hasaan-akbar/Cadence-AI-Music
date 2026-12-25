import 'dart:async';

import 'package:cadence_ai_backend/src/config/security_config.dart';
import 'package:cadence_ai_backend/src/modules/auth/services/password_hash_service.dart';
import 'package:test/test.dart';

void main() {
  group('PasswordHashService non-blocking Argon2id isolate execution', () {
    const config = SecurityConfig(
      jwtSecret: 'test-secret-key-at-least-32-characters-long',
      accessTokenExpiry: '15m',
      refreshTokenExpiry: '30d',
      corsAllowedOrigins: <String>[],
      argon2MemoryKiB: 19456,
      argon2Iterations: 2,
      argon2Parallelism: 1,
      argon2HashLength: 32,
    );

    test(
      'hashPassword and verifyPassword keep the main event loop responsive',
      () async {
        final service = PasswordHashService(config, maxConcurrentIsolates: 2);

        // Measure main-isolate event-loop responsiveness with a 20ms heartbeat
        // while Argon2id runs in a worker isolate.
        var maxTickGapMs = 0;
        var tickCount = 0;
        final sw = Stopwatch()..start();
        var lastTickMs = 0;
        final timer = Timer.periodic(const Duration(milliseconds: 20), (_) {
          final nowMs = sw.elapsedMilliseconds;
          final gap = nowMs - lastTickMs;
          if (tickCount > 0 && gap > maxTickGapMs) {
            maxTickGapMs = gap;
          }
          lastTickMs = nowMs;
          tickCount++;
        });

        try {
          final hash = await service.hashPassword('CadenceSecure#2026');
          final valid = await service.verifyPassword(
            password: 'CadenceSecure#2026',
            encodedHash: hash,
          );
          final invalid = await service.verifyPassword(
            password: 'WrongPassword#2026',
            encodedHash: hash,
          );

          expect(hash.startsWith(r'$argon2id$v=19$m=19456,t=2,p=1$'), isTrue);
          expect(valid, isTrue);
          expect(invalid, isFalse);
          // Heartbeat timer must have ticked repeatedly while Argon2id ran.
          expect(tickCount, greaterThan(5));
          // Main event loop should not suffer a 500ms+ freeze.
          expect(maxTickGapMs, lessThan(250));
        } finally {
          timer.cancel();
        }
      },
    );

    test(
      'handles concurrent password hashes cleanly behind bounded semaphore',
      () async {
        final service = PasswordHashService(config, maxConcurrentIsolates: 2);
        final hashes = await Future.wait<String>(<Future<String>>[
          service.hashPassword('PasswordOne#1'),
          service.hashPassword('PasswordTwo#2'),
          service.hashPassword('PasswordThree#3'),
          service.hashPassword('PasswordFour#4'),
        ]);

        expect(hashes.length, 4);
        expect(hashes.toSet().length, 4);
        expect(
          await service.verifyPassword(
            password: 'PasswordThree#3',
            encodedHash: hashes[2],
          ),
          isTrue,
        );
      },
    );
  });
}
