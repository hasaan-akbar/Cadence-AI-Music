import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_conversation_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_response_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/chat_message_model.dart';
import 'package:cadence_ai/features/ai_assistant/providers/assistant_provider.dart';
import 'package:cadence_ai/features/ai_assistant/repositories/assistant_repository.dart';
import 'package:cadence_ai/features/ai_assistant/screens/ai_assistant_screen.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeAssistantRepository extends AssistantRepository {
  _FakeAssistantRepository({
    this.initialMessages = const <ChatMessageModel>[],
    this.failNextSend = false,
    this.sendCompleter,
  });

  List<ChatMessageModel> initialMessages;
  bool failNextSend;
  Completer<AssistantResponseModel>? sendCompleter;

  final List<String> sentPrompts = <String>[];
  final List<String?> sentIdempotencyKeys = <String?>[];
  int clearCalls = 0;

  @override
  Future<AssistantHistoryPayload> fetchHistory({
    required String accessToken,
    int limit = 50,
    String? conversationId,
  }) async {
    return AssistantHistoryPayload(
      messages: initialMessages,
      suggestedPrompts: const <String>[
        'Create a late-night focus playlist',
        'Preview a punchier drum stem balance',
      ],
      providerStatus: const AssistantProviderStatus(
        provider: 'python_agent',
        modelVersion: 'cadence-agent-v1',
        externalConfigured: true,
      ),
    );
  }

  @override
  Future<AssistantResponseModel> askAssistant(
    String prompt, {
    String? accessToken,
    String? conversationId,
    String? idempotencyKey,
    Map<String, dynamic>? playbackContext,
  }) async {
    sentPrompts.add(prompt);
    sentIdempotencyKeys.add(idempotencyKey);

    if (sendCompleter != null) {
      return sendCompleter!.future;
    }

    if (failNextSend) {
      failNextSend = false;
      throw const NetworkException(
        'AI provider temporarily unavailable. Please retry.',
      );
    }

    final now = DateTime.now();
    final proposal = AssistantPlaylistProposal(
      title: 'Silicon Dusk → Tape Reverie',
      subtitle: '2 catalogue tracks',
      categoryLabel: 'Playlist Proposal',
      tracks: const <AssistantRecommendedTrack>[
        AssistantRecommendedTrack(
          id: 'trk_1',
          title: 'Sub-Atmospheric Entry',
          artistId: 'art_1',
          artistName: 'Kaelen Vance',
          audioUrl: 'https://cdn.cadence.local/sub.mp3',
          durationSeconds: 245,
          bpm: 120,
        ),
        AssistantRecommendedTrack(
          id: 'trk_2',
          title: 'Tape Reverie',
          artistId: 'art_2',
          artistName: 'Nadia Noor',
          audioUrl: 'https://cdn.cadence.local/tape.mp3',
          durationSeconds: 215,
          bpm: 96,
        ),
      ],
      totalDurationSeconds: 460,
    );

    final userMsg = ChatMessageModel(
      id: 'srv_user_${sentPrompts.length}',
      content: prompt,
      isUser: true,
      timestamp: now,
      idempotencyKey: idempotencyKey,
    );
    final aiMsg = ChatMessageModel(
      id: 'srv_ai_${sentPrompts.length}',
      content: 'Assembled a 2-track transitional proposal. Preview or confirm below.',
      isUser: false,
      timestamp: now.add(const Duration(milliseconds: 5)),
      intent: 'playlist_proposal',
      badgeLabel: 'Playlist Proposal',
      proposal: proposal,
      recommendedTrackIds: const <String>['trk_1', 'trk_2'],
      suggestedPrompts: const <String>['Make it slower for study'],
      provider: 'python_agent',
      modelVersion: 'cadence-agent-v1',
    );

    return AssistantResponseModel(
      replyText: aiMsg.content,
      userMessage: userMsg,
      assistantMessage: aiMsg,
      recommendedTrackIds: aiMsg.recommendedTrackIds,
      suggestedPrompts: aiMsg.suggestedPrompts,
      proposal: proposal,
      intent: 'playlist_proposal',
      badgeLabel: 'Playlist Proposal',
      provider: 'python_agent',
      modelVersion: 'cadence-agent-v1',
    );
  }

  @override
  Future<List<AssistantConversationModel>> listConversations({
    required String accessToken,
    int limit = 20,
    bool includeArchived = false,
  }) async {
    return const <AssistantConversationModel>[];
  }

  @override
  Future<AssistantConversationModel> createConversation({
    required String accessToken,
    String? title,
  }) async {
    final now = DateTime.now();
    return AssistantConversationModel(
      id: 'conv_test_1',
      title: title ?? 'New Conversation',
      createdAt: now,
      updatedAt: now,
    );
  }

  @override
  Future<int> clearHistory({
    required String accessToken,
    String? conversationId,
  }) async {
    clearCalls++;
    initialMessages = const <ChatMessageModel>[];
    return 2;
  }
}

Widget _wrapScreen({
  required AssistantProvider assistantProvider,
  QueueProvider? queueProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AssistantProvider>.value(value: assistantProvider),
      if (queueProvider != null)
        ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
    ],
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: AiAssistantScreen(provider: assistantProvider),
    ),
  );
}

void main() {
  testWidgets(
    'shows sign-in protection gate when user is unauthenticated (SRS FR-SEC-01)',
    (tester) async {
      final repo = _FakeAssistantRepository();
      final provider = AssistantProvider(
        repository: repo,
        readAccessToken: () async => null,
      );

      await tester.pumpWidget(_wrapScreen(assistantProvider: provider));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('assistant_auth_required')), findsOneWidget);
      expect(find.text('Sign In to Use AI Assistant'), findsOneWidget);
      expect(
        find.byKey(const Key('assistant_auth_signin_button')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'renders empty state suggestion cards, typing indicator while waiting, and proposal card with queue confirmation',
    (tester) async {
      final completer = Completer<AssistantResponseModel>();
      final repo = _FakeAssistantRepository(sendCompleter: completer);
      final provider = AssistantProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );
      final queueProvider = QueueProvider();

      await tester.pumpWidget(
        _wrapScreen(assistantProvider: provider, queueProvider: queueProvider),
      );
      await tester.pumpAndSettle();

      // Empty state with starter suggestion cards
      expect(find.byKey(const Key('assistant_empty_state')), findsOneWidget);
      expect(find.byKey(const Key('assistant_starter_card_0')), findsOneWidget);

      // Tap a starter suggestion card -> triggers request & shows typing indicator
      await tester.tap(find.byKey(const Key('assistant_starter_card_0')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(
        find.byKey(const Key('assistant_typing_indicator')),
        findsOneWidget,
      );
      expect(find.text('Cadence AI is thinking...'), findsOneWidget);

      // Complete backend response
      final now = DateTime.now();
      const proposal = AssistantPlaylistProposal(
        title: 'Silicon Dusk → Tape Reverie',
        subtitle: '2 catalogue tracks',
        categoryLabel: 'Playlist Proposal',
        tracks: <AssistantRecommendedTrack>[
          AssistantRecommendedTrack(
            id: 'trk_1',
            title: 'Sub-Atmospheric Entry',
            artistId: 'art_1',
            artistName: 'Kaelen Vance',
            audioUrl: 'https://cdn.cadence.local/sub.mp3',
            durationSeconds: 245,
            bpm: 120,
          ),
        ],
        totalDurationSeconds: 245,
      );
      completer.complete(
        AssistantResponseModel(
          replyText: 'Built a focused playlist proposal for your review.',
          userMessage: ChatMessageModel(
            id: 'u1',
            content: 'Create a transitional playlist for late-night focus',
            isUser: true,
            timestamp: now,
          ),
          assistantMessage: ChatMessageModel(
            id: 'a1',
            content: 'Built a focused playlist proposal for your review.',
            isUser: false,
            timestamp: now,
            intent: 'playlist_proposal',
            badgeLabel: 'Playlist Proposal',
            proposal: proposal,
          ),
          proposal: proposal,
          provider: 'python_agent',
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Silicon Dusk → Tape Reverie'), findsOneWidget);
      expect(find.byKey(const Key('assistant_load_queue_a1')), findsOneWidget);

      // Tap Load Queue -> opens SRS FR-AI-04 / BR-004 confirmation dialog
      await tester.tap(find.byKey(const Key('assistant_load_queue_a1')));
      await tester.pumpAndSettle();

      expect(find.text('Load Proposed Tracks'), findsOneWidget);
      await tester.tap(find.byKey(const Key('assistant_queue_append_confirm')));
      await tester.pumpAndSettle();

      expect(queueProvider.length, 1);
      expect(queueProvider.queue.first.id, 'trk_1');
    },
  );

  testWidgets(
    'handles send failure with inline error bubble and retries using same BR-011 idempotency key',
    (tester) async {
      final repo = _FakeAssistantRepository(failNextSend: true);
      final provider = AssistantProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      await tester.pumpWidget(_wrapScreen(assistantProvider: provider));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('assistant_prompt_input')),
        'Recommend ambient tracks',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('assistant_send_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('AI provider temporarily unavailable. Please retry.'),
        findsOneWidget,
      );
      expect(repo.sentIdempotencyKeys.length, 1);
      final firstKey = repo.sentIdempotencyKeys.first;
      expect(firstKey, isNotNull);

      // Tap Retry button inside error card
      final retryFinder = find.text('Retry');
      expect(retryFinder, findsOneWidget);
      await tester.tap(retryFinder);
      await tester.pumpAndSettle();

      expect(repo.sentIdempotencyKeys.length, 2);
      expect(repo.sentIdempotencyKeys.last, firstKey);
      expect(find.text('Silicon Dusk → Tape Reverie'), findsOneWidget);
    },
  );

  testWidgets(
    'renders persisted conversation history and preview-only stem matrix',
    (tester) async {
      final now = DateTime.now();
      final repo = _FakeAssistantRepository(
        initialMessages: <ChatMessageModel>[
          ChatMessageModel(
            id: 'm1',
            content: 'Make the drums punchier and mute vocals',
            isUser: true,
            timestamp: now,
          ),
          ChatMessageModel(
            id: 'm2',
            content: 'Prepared a preview-only stem balance suggestion.',
            isUser: false,
            timestamp: now,
            intent: 'stem_preview',
            badgeLabel: 'Stem Preview',
            stemPreview: const AssistantStemPreview(
              notice: 'Preview only — no audio was modified.',
              isPreviewOnly: true,
              stems: <AssistantStemControl>[
                AssistantStemControl(
                  name: 'Drums',
                  label: 'Drums +3.0dB',
                  status: 'boosted',
                ),
                AssistantStemControl(
                  name: 'Vocals',
                  label: 'Vocals MUTED',
                  status: 'muted',
                ),
              ],
            ),
          ),
        ],
      );
      final provider = AssistantProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      await tester.pumpWidget(_wrapScreen(assistantProvider: provider));
      await tester.pumpAndSettle();

      expect(
        find.text('Make the drums punchier and mute vocals'),
        findsOneWidget,
      );
      expect(find.text('PREVIEW ONLY'), findsOneWidget);
      expect(find.text('Drums +3.0dB'), findsOneWidget);
      expect(find.text('Vocals MUTED'), findsOneWidget);
    },
  );
}
