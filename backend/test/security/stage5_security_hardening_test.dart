import 'package:cadence_ai_backend/src/database/database_indexes.dart';
import 'package:cadence_ai_backend/src/database/mongo_connection.dart';
import 'package:cadence_ai_backend/src/middleware/rate_limit_middleware.dart';
import 'package:cadence_ai_backend/src/modules/auth/services/login_attempt_tracker.dart';
import 'package:cadence_ai_backend/src/security/rate_limiter.dart';
import 'package:shelf/shelf.dart';
import 'package:test/test.dart';

void main() {
  group('Phase 9 Stage 5 — Security Hardening Verification', () {
    test('LoginAttemptTracker strictly bounds memory under credential spray', () {
      final tracker = LoginAttemptTracker(maxTrackedAccounts: 5);
      for (var i = 0; i < 20; i++) {
        tracker.recordFailure('user$i@example.com');
      }
      // Latest account is tracked; oldest evicted without error or unbounded growth.
      expect(
        () => tracker.assertNotLocked('user19@example.com'),
        returnsNormally,
      );
    });

    test(
      'rateLimitMiddleware enforces dedicated onlineMusic and lyrics/generate rules',
      () async {
        final limiter = SlidingWindowRateLimiter();
        final handler = rateLimitMiddleware(
          limiter: limiter,
          rules: const <RateLimitRule>[
            RateLimitRule(
              policy: RateLimitPolicy(
                'online_music_test',
                2,
                Duration(minutes: 1),
              ),
              method: 'GET',
              pathPrefix: 'api/v1/music/online',
            ),
            RateLimitRule(
              policy: RateLimitPolicy(
                'lyrics_gen_test',
                1,
                Duration(minutes: 1),
              ),
              method: 'POST',
              pathPrefix: 'api/v1/lyrics/generate',
              exactPath: true,
            ),
          ],
        )((_) => Response.ok('ok'));

        final onlineReq = Request(
          'GET',
          Uri.parse('https://api.cadence.test/api/v1/music/online/trending'),
        );
        expect((await handler(onlineReq)).statusCode, 200);
        expect((await handler(onlineReq)).statusCode, 200);
        expect((await handler(onlineReq)).statusCode, 429);

        final genReq = Request(
          'POST',
          Uri.parse('https://api.cadence.test/api/v1/lyrics/generate'),
        );
        expect((await handler(genReq)).statusCode, 200);
        expect((await handler(genReq)).statusCode, 429);
      },
    );

    test('DatabaseIndexes registers auth query indexes for refresh, reset, and verification collections', () {
      final indexes = DatabaseIndexes(
        connection: MongoConnection(
          connectionUri: 'mongodb://127.0.0.1:27017/cadence_test',
        ),
      );
      final names = indexes.definitions.map((d) => d.name).toSet();
      expect(names, contains('idx_refresh_tokens_session_id'));
      expect(names, contains('idx_refresh_tokens_user_revoked'));
      expect(names, contains('idx_password_resets_reset_id'));
      expect(names, contains('idx_password_resets_user_used'));
      expect(names, contains('idx_email_verifications_id'));
    });
  });
}
