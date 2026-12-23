import 'package:cadence_ai/features/ai_assistant/models/assistant_conversation_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_recommendation_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_response_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/chat_message_model.dart';
import 'package:cadence_ai/features/ai_assistant/providers/assistant_provider.dart';
import 'package:cadence_ai/features/ai_assistant/repositories/assistant_repository.dart';
import 'package:cadence_ai/features/ai_assistant/services/ai_response_processor.dart';
import 'package:cadence_ai/features/ai_assistant/services/music_context_provider.dart';
import 'package:cadence_ai/features/ai_assistant/services/user_preference_context_builder.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/settings/models/settings_model.dart';
import 'package:cadence_ai/features/settings/providers/settings_provider.dart';
import 'package:cadence_ai/features/settings/repositories/settings_repository.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:flutter_test/flutter_test.dart';

class _Phase7FakeAssistantRepository extends AssistantRepository {
  final List<AssistantConversationModel> storedConversations =
      <AssistantConversationModel>[];
  String? lastHistoryConversationId;
  String? lastSentConversationId;

  @override
  Future<AssistantHistoryPayload> fetchHistory({
    required String accessToken,
    int limit = 50,
    String? conversationId,
  }) async {
    lastHistoryConversationId = conversationId;
    return const AssistantHistoryPayload(
      messages: <ChatMessageModel>[],
      suggestedPrompts: <String>['Suggest chill ambient tracks'],
      providerStatus: AssistantProviderStatus(
        provider: 'catalog_assistant',
        modelVersion: 'cadence-catalog-v1',
      ),
    );
  }

  @override
  Future<List<AssistantConversationModel>> listConversations({
    required String accessToken,
    int limit = 20,
    bool includeArchived = false,
  }) async {
    return List<AssistantConversationModel>.from(storedConversations);
  }

  @override
  Future<AssistantConversationModel> createConversation({
    required String accessToken,
    String? title,
  }) async {
    final now = DateTime.now();
    final conv = AssistantConversationModel(
      id: 'conv_${storedConversations.length + 1}',
      title: title ?? 'New Conversation',
      createdAt: now,
      updatedAt: now,
    );
    storedConversations.insert(0, conv);
    return conv;
  }

  @override
  Future<void> deleteConversation({
    required String conversationId,
    required String accessToken,
  }) async {
    storedConversations.removeWhere((c) => c.id == conversationId);
  }

  @override
  Future<AssistantResponseModel> askAssistant(
    String prompt, {
    String? accessToken,
    String? conversationId,
    String? idempotencyKey,
    Map<String, dynamic>? playbackContext,
  }) async {
    lastSentConversationId = conversationId;
    return AssistantResponseModel(
      replyText: 'Grounded response for "$prompt".\u0000',
      conversationId: conversationId,
      intent: AssistantIntent.trackRecommendation,
      badgeLabel: 'Catalogue Match',
      suggestedPrompts: const <String>['  Make it slower  ', ''],
      provider: 'gemini',
      modelVersion: 'gemini-2.0-flash',
      personalizationApplied: true,
      processingLatencyMs: 142,
    );
  }

  @override
  Future<AssistantRecommendationResult> fetchRecommendations({
    required String accessToken,
    String? seedPrompt,
    String? mood,
    List<String> genres = const <String>[],
    String? language,
    int? minBpm,
    int? maxBpm,
    int limit = 6,
    int page = 1,
    Map<String, dynamic>? playbackContext,
  }) async {
    return const AssistantRecommendationResult(
      items: <AssistantRecommendationItem>[
        AssistantRecommendationItem(
          track: AssistantRecommendedTrack(
            id: 'trk_1',
            title: 'Tape Reverie',
            artistId: 'art_2',
            artistName: 'Nadia Noor',
            bpm: 96,
            genres: <String>['Lo-Fi'],
          ),
          score: 1.95,
          reason: 'Aligned with your favorite genres',
          matchedSignals: <String>['favorite_genre', 'query_match'],
        ),
      ],
      strategy: 'personalized_catalog',
      personalizationApplied: true,
      extractedKeywords: <String>['focus'],
    );
  }
}

class _InMemorySettingsRepository extends SettingsRepository {
  _InMemorySettingsRepository(this._settings);

  SettingsModel _settings;

  @override
  Future<SettingsModel> getSettings({String? accessToken}) async => _settings;

  @override
  Future<SettingsModel> saveSettings(
    SettingsModel settings, {
    String? accessToken,
    Map<String, dynamic>? partialBackendPayload,
  }) async {
    _settings = settings;
    return settings;
  }
}

void main() {
  group('Phase 7.1 Flutter AI Assistant Architecture', () {
    test(
      'MusicContextProvider aggregates QueueProvider without modifying player state',
      () {
        final queueProvider = QueueProvider();
        queueProvider.setQueue(const <TrackModel>[
          TrackModel(
            id: 'trk_1',
            title: 'Sub-Atmospheric Entry',
            artistId: 'art_1',
            artistName: 'Kaelen Vance',
            audioUrl: 'https://cdn.cadence.local/sub.mp3',
            durationSeconds: 245,
          ),
          TrackModel(
            id: 'trk_2',
            title: 'Tape Reverie',
            artistId: 'art_2',
            artistName: 'Nadia Noor',
            audioUrl: 'https://cdn.cadence.local/tape.mp3',
            durationSeconds: 215,
          ),
        ]);

        final contextProvider = MusicContextProvider(
          queueProvider: queueProvider,
        );
        final snapshot = contextProvider.captureSnapshot();
        expect(snapshot.isEmpty, isFalse);
        expect(snapshot.queueTrackIds, <String>['trk_1', 'trk_2']);

        final apiJson = contextProvider.captureApiContext();
        expect(apiJson, isNotNull);
        expect(apiJson!['queueTrackIds'], <String>['trk_1', 'trk_2']);
      },
    );

    test(
      'UserPreferenceContextBuilder honors privacy flags from SettingsProvider',
      () async {
        final settingsProvider = SettingsProvider(
          repository: _InMemorySettingsRepository(
            const SettingsModel(
              preferredLanguage: MusicLanguage.urdu,
              personalizationEnabled: true,
              privateSession: true,
              aiCopilotEnabled: true,
            ),
          ),
        );
        await settingsProvider.load();

        final builder = UserPreferenceContextBuilder(
          settingsProvider: settingsProvider,
        );
        final ctx = builder.build(favoriteGenres: const <String>['Ambient']);

        expect(ctx.preferredLanguage, MusicLanguage.urdu);
        expect(ctx.privateSession, isTrue);
        expect(ctx.canPersonalize, isFalse);
        // Favorite genres omitted when privateSession is enabled
        expect(ctx.toApiJson().containsKey('favoriteGenres'), isFalse);
      },
    );

    test(
      'AiResponseProcessor sanitizes text, suggested prompts, and resolves provider status',
      () {
        const processor = AiResponseProcessor();
        const response = AssistantResponseModel(
          replyText: '  Hello\u0007 world  ',
          intent: AssistantIntent.trackRecommendation,
          suggestedPrompts: <String>['  Prompt A  ', '', 'Prompt A', 'Prompt B'],
          provider: 'gemini',
          modelVersion: 'gemini-2.0-flash',
          personalizationApplied: true,
          processingLatencyMs: 95,
        );

        final msg = processor.toAssistantMessage(
          response,
          fallbackConversationId: 'conv_99',
        );
        expect(msg.content, 'Hello world');
        expect(msg.conversationId, 'conv_99');
        expect(msg.personalizationApplied, isTrue);
        expect(msg.processingLatencyMs, 95);
        expect(msg.suggestedPrompts, <String>['Prompt A', 'Prompt B']);

        final status = processor.resolveProviderStatus(
          response,
          current: const AssistantProviderStatus(),
        );
        expect(status.provider, 'gemini');
        expect(status.externalConfigured, isTrue);
      },
    );

    test(
      'AssistantProvider manages conversation threads, scoped prompts, recommendations, and sign-out cleanup',
      () async {
        final repo = _Phase7FakeAssistantRepository();
        final provider = AssistantProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        final created = await provider.createConversation(
          title: 'Evening Focus',
        );
        expect(created, isNotNull);
        expect(provider.activeConversationId, 'conv_1');
        expect(provider.conversations.length, 1);

        final sent = await provider.sendPrompt('Find lo-fi focus tracks');
        expect(sent, isTrue);
        expect(repo.lastSentConversationId, 'conv_1');
        expect(provider.messages.last.content, 'Grounded response for "Find lo-fi focus tracks".');
        expect(provider.messages.last.personalizationApplied, isTrue);
        expect(provider.providerStatus.provider, 'gemini');

        final recResult = await provider.loadRecommendations(mood: 'focus');
        expect(recResult, isNotNull);
        expect(recResult!.personalizationApplied, isTrue);
        expect(provider.latestRecommendations?.items.length, 1);

        await provider.selectConversation('conv_1');
        expect(repo.lastHistoryConversationId, 'conv_1');

        final deleted = await provider.deleteConversation('conv_1');
        expect(deleted, isTrue);
        expect(provider.activeConversationId, isNull);
        expect(provider.conversations, isEmpty);

        provider.clearForSignOut();
        expect(provider.latestRecommendations, isNull);
        expect(provider.isUnauthenticated, isTrue);
      },
    );
  });
}
