import 'dart:convert';
import 'dart:io';

import 'package:cadence_ai_backend/backend.dart';
import 'package:test/test.dart';

void main() {
  group('Stage 10.9 — AI Hub Reliability & UTF-8 Multi-Turn Fix', () {
    late HttpServer mockLlmServer;
    int requestCount = 0;
    int failFirstNAttempts = 0;
    int forcedStatusCode = 200;
    String? forcedRawBody;
    final List<Map<String, dynamic>> receivedPayloads =
        <Map<String, dynamic>>[];

    setUp(() async {
      requestCount = 0;
      failFirstNAttempts = 0;
      forcedStatusCode = 200;
      forcedRawBody = null;
      receivedPayloads.clear();

      mockLlmServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      mockLlmServer.listen((HttpRequest req) async {
        requestCount++;
        final rawBody = await utf8.decoder.bind(req).join();
        if (rawBody.trim().isNotEmpty) {
          receivedPayloads.add(jsonDecode(rawBody) as Map<String, dynamic>);
        }

        if (failFirstNAttempts > 0 && requestCount <= failFirstNAttempts) {
          req.response.statusCode = 503;
          req.response.write('{"error":"temporary upstream outage"}');
          await req.response.close();
          return;
        }

        if (forcedStatusCode != 200) {
          req.response.statusCode = forcedStatusCode;
          req.response.write('{"error":"forced_$forcedStatusCode"}');
          await req.response.close();
          return;
        }

        req.response.statusCode = 200;
        req.response.headers.contentType = ContentType.json;
        if (forcedRawBody != null) {
          req.response.write(forcedRawBody);
        } else {
          // Include Unicode smart apostrophe (U+2019), non-breaking hyphen (U+2011),
          // em-dash (U+2014), and Urdu/Hindi script — exact trigger of the
          // pre-fix Latin-1 ArgumentError on Turn 2+!
          req.response.write(
            jsonEncode(<String, Object?>{
              'choices': <Map<String, Object?>>[
                <String, Object?>{
                  'message': <String, Object?>{
                    'content': jsonEncode(<String, Object?>{
                      'replyText':
                          'Here’s a late‑night mix — curated with Bollywood & اردو vibes (turn $requestCount).',
                      'intent': 'playlist_proposal',
                      'badgeLabel': 'Playlist Proposal',
                      'recommendedTrackIds': <Object?>[1087506, 'ANM13'],
                      'proposal': <String, Object?>{
                        'title': 'Late‑Night Drive',
                        'subtitle': 'Curated multi-turn mix',
                        'categoryLabel': 'Playlist Proposal',
                        'trackIds': <Object?>[1087506, 'ANM13'],
                      },
                      'suggestedPrompts': <String>[
                        'Recommend similar tracks',
                        'Build an upbeat workout mix',
                      ],
                    }),
                  },
                },
              ],
            }),
          );
        }
        await req.response.close();
      });
    });

    tearDown(() async {
      await mockLlmServer.close(force: true);
    });

    ConfiguredAssistantAiGateway buildGateway({
      bool fallbackToCatalogOnOutage = false,
      int maxTransientRetries = 0,
      int timeoutSeconds = 5,
    }) {
      return ConfiguredAssistantAiGateway(
        config: AiProviderConfig(
          provider: 'openai',
          apiBaseUrl: 'http://127.0.0.1:${mockLlmServer.port}/v1',
          apiKey: 'test_secret_api_key_never_leaked',
          model: 'openai/gpt-oss-120b',
          timeoutSeconds: timeoutSeconds,
        ),
        fallbackToCatalogOnOutage: fallbackToCatalogOnOutage,
        maxTransientRetries: maxTransientRetries,
      );
    }

    const candidates = <AssistantTrackRecord>[
      AssistantTrackRecord(
        trackId: '1087506',
        title: 'Bollywood - Chillout Mix',
        artistId: '386200',
        artistName: 'Hasenchat',
        audioUrl: 'https://prod-1.storage.jamendo.com/?trackid=1087506',
        durationSeconds: 210,
      ),
      AssistantTrackRecord(
        trackId: 'ANM13',
        title: 'Bombay Tu Hi Re x ATTLAS',
        artistId: 'eA8qD',
        artistName: 'PARTYPREET',
        audioUrl: '/api/v1/music/online/audius/tracks/ANM13/stream',
        durationSeconds: 150,
      ),
    ];

    test('handles 5 consecutive turns with Unicode smart quotes, dashes, and non-Latin scripts without ArgumentError', () async {
      final gateway = buildGateway();
      addTearDown(() => gateway.close(force: true));

      final history = <AssistantMessageRecord>[];
      const prompts = <String>[
        'Hello!',
        'Recommend Bollywood songs for a late‑night drive 🎵',
        'Build a workout playlist — high energy!',
        'Suggest songs similar to Tum Hi Ho (تم ہی ہو)',
        'What are some chill acoustic tracks?',
      ];

      for (var i = 0; i < prompts.length; i++) {
        final result = await gateway.generateReply(
          AssistantGatewayRequest(
            userId: 'user_1',
            requestId: 'req_$i',
            prompt: prompts[i],
            recentMessages: List<AssistantMessageRecord>.unmodifiable(history),
            catalogCandidates: candidates,
          ),
        );
        expect(result.replyText, contains('turn ${i + 1}'));
        expect(result.proposal, isNotNull);
        // Verify numeric trackId 1087506 was safely coerced without TypeError
        expect(
          result.proposal!.tracks.map((t) => t.trackId),
          containsAll(<String>['1087506', 'ANM13']),
        );

        history.add(
          AssistantMessageRecord(
            messageId: 'u_$i',
            userId: 'user_1',
            role: AssistantMessageRole.user,
            content: prompts[i],
            createdAt: DateTime.now().toUtc(),
          ),
        );
        history.add(
          AssistantMessageRecord(
            messageId: 'a_$i',
            userId: 'user_1',
            role: AssistantMessageRole.assistant,
            content: result.replyText,
            createdAt: DateTime.now().toUtc(),
          ),
        );
      }

      // Verify conversation history window sends the MOST RECENT 8 messages, not oldest 8
      final lastSentMessages = receivedPayloads.last['messages'] as List;
      // 1 system + 8 recent history + 1 current user turn = 10
      expect(lastSentMessages, hasLength(10));
      expect(
        (lastSentMessages[1] as Map)['content'],
        prompts[0],
      );
    });

    test('retries transient 503 once when maxTransientRetries is enabled and succeeds without throwing', () async {
      failFirstNAttempts = 1;
      final gateway = buildGateway(maxTransientRetries: 1);
      addTearDown(() => gateway.close(force: true));

      final result = await gateway.generateReply(
        const AssistantGatewayRequest(
          userId: 'user_1',
          requestId: 'req_retry',
          prompt: 'Recommend workout music',
          recentMessages: <AssistantMessageRecord>[],
          catalogCandidates: candidates,
        ),
      );
      expect(requestCount, 2);
      expect(result.replyText, isNotEmpty);
    });

    test('handles 401 invalid credentials and 429 rate limits cleanly without leaking API key', () async {
      final gateway = buildGateway();
      addTearDown(() => gateway.close(force: true));

      forcedStatusCode = 401;
      await expectLater(
        () => gateway.generateReply(
          const AssistantGatewayRequest(
            userId: 'user_1',
            requestId: 'req_401',
            prompt: 'Hello',
            recentMessages: <AssistantMessageRecord>[],
            catalogCandidates: candidates,
          ),
        ),
        throwsA(
          isA<ServiceUnavailableException>()
              .having((e) => e.code, 'code', 'ai_invalid_credentials')
              .having(
                (e) => e.message,
                'message',
                isNot(contains('test_secret_api_key_never_leaked')),
              ),
        ),
      );

      forcedStatusCode = 429;
      await expectLater(
        () => gateway.generateReply(
          const AssistantGatewayRequest(
            userId: 'user_1',
            requestId: 'req_429',
            prompt: 'Hello',
            recentMessages: <AssistantMessageRecord>[],
            catalogCandidates: candidates,
          ),
        ),
        throwsA(isA<TooManyRequestsException>()),
      );
    });
  });
}
