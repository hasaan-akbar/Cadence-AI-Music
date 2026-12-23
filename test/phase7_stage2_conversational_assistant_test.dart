import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_conversation_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_response_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/chat_message_model.dart';
import 'package:cadence_ai/features/ai_assistant/providers/assistant_provider.dart';
import 'package:cadence_ai/features/ai_assistant/repositories/assistant_repository.dart';
import 'package:cadence_ai/features/ai_assistant/screens/ai_assistant_screen.dart';
import 'package:cadence_ai/features/ai_assistant/services/music_context_provider.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:cadence_ai/features/playlists/models/playlist_model.dart';
import 'package:cadence_ai/features/playlists/providers/playlist_provider.dart';
import 'package:cadence_ai/features/playlists/repositories/playlist_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Phase72FakeRepository extends AssistantRepository {
  final List<AssistantConversationModel> conversations =
      <AssistantConversationModel>[
        AssistantConversationModel(
          id: 'conv_prev',
          title: 'Late-Night Ambient Session',
          createdAt: DateTime(2026, 12, 20),
          updatedAt: DateTime(2026, 12, 21),
          lastMessagePreview: 'Here are 2 ambient tracks to preview.',
          messageCount: 2,
        ),
      ];

  final Map<String, List<ChatMessageModel>> messagesByConv =
      <String, List<ChatMessageModel>>{
        'conv_prev': <ChatMessageModel>[
          ChatMessageModel(
            id: 'm_prev_1',
            conversationId: 'conv_prev',
            content: 'Find ambient tracks by Kaelen Vance',
            isUser: true,
            timestamp: DateTime(2026, 12, 21, 10, 0),
          ),
          ChatMessageModel(
            id: 'm_prev_2',
            conversationId: 'conv_prev',
            content: 'Here is a matching ambient track from the catalogue.',
            isUser: false,
            timestamp: DateTime(2026, 12, 21, 10, 1),
            intent: AssistantIntent.trackRecommendation,
            badgeLabel: 'Artist Discovery',
            proposal: const AssistantPlaylistProposal(
              title: 'Kaelen Vance Discovery',
              subtitle: '1 catalogue track',
              categoryLabel: 'Artist Discovery',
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
            ),
          ),
        ],
      };

  @override
  Future<AssistantHistoryPayload> fetchHistory({
    required String accessToken,
    int limit = 50,
    String? conversationId,
  }) async {
    return AssistantHistoryPayload(
      messages: conversationId != null
          ? (messagesByConv[conversationId] ?? const <ChatMessageModel>[])
          : const <ChatMessageModel>[],
      suggestedPrompts: const <String>['What is in my library?'],
    );
  }

  @override
  Future<List<AssistantConversationModel>> listConversations({
    required String accessToken,
    int limit = 20,
    bool includeArchived = false,
  }) async {
    return List<AssistantConversationModel>.from(conversations);
  }

  @override
  Future<AssistantConversationModel> createConversation({
    required String accessToken,
    String? title,
  }) async {
    final now = DateTime.now();
    final created = AssistantConversationModel(
      id: 'conv_new_${conversations.length + 1}',
      title: title ?? 'New Conversation',
      createdAt: now,
      updatedAt: now,
    );
    conversations.insert(0, created);
    return created;
  }

  @override
  Future<void> deleteConversation({
    required String conversationId,
    required String accessToken,
  }) async {
    conversations.removeWhere((c) => c.id == conversationId);
    messagesByConv.remove(conversationId);
  }
}

class _FakePlaylistRepository extends PlaylistRepository {
  @override
  Future<PlaylistsHubPayload> fetchPlaylistsHub({
    PlaylistsFilter filter = PlaylistsFilter.all,
    PlaylistsSort sort = PlaylistsSort.recent,
    String query = '',
    int limit = 50,
    String? accessToken,
  }) async {
    return const PlaylistsHubPayload(
      isAuthenticated: true,
      activeFilter: PlaylistsFilter.all,
      activeSort: PlaylistsSort.recent,
      query: '',
      counts: PlaylistsHubCounts(all: 2),
      playlists: <PlaylistModel>[
        PlaylistModel(
          id: 'pl_1',
          ownerId: 'usr_1',
          title: 'Deep Work',
          trackCount: 12,
        ),
        PlaylistModel(
          id: 'pl_2',
          ownerId: 'usr_1',
          title: 'Evening Chill',
          trackCount: 8,
        ),
      ],
    );
  }
}

void main() {
  testWidgets(
    'allows opening conversation history, revisiting previous thread with rich music card, and starting a new conversation',
    (tester) async {
      final repo = _Phase72FakeRepository();
      final provider = AssistantProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AssistantProvider>.value(value: provider),
            ChangeNotifierProvider<QueueProvider>(
              create: (_) => QueueProvider(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: AiAssistantScreen(provider: provider),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open conversation history sheet
      expect(
        find.byKey(const Key('assistant_conversations_button')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('assistant_conversations_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('assistant_conversation_history_sheet')),
        findsOneWidget,
      );
      expect(find.text('Late-Night Ambient Session'), findsOneWidget);

      // Revisit the saved conversation -> loads messages & shows title + artist on music card
      await tester.tap(
        find.byKey(const Key('assistant_conversation_item_conv_prev')),
      );
      await tester.pumpAndSettle();

      expect(provider.activeConversationId, 'conv_prev');
      expect(find.text('Sub-Atmospheric Entry'), findsOneWidget);
      expect(find.text('Kaelen Vance'), findsOneWidget);
      expect(find.byKey(const Key('assistant_preview_play_m_prev_2')), findsOneWidget);

      // Start a brand-new conversation from the top bar
      await tester.tap(find.byKey(const Key('assistant_new_chat_button')));
      await tester.pumpAndSettle();

      expect(provider.activeConversationId, 'conv_new_2');
      expect(provider.messages, isEmpty);
      expect(find.byKey(const Key('assistant_empty_state')), findsOneWidget);
    },
  );

  test(
    'MusicContextProvider captures saved playlists and queue tracks strictly from available providers',
    () async {
      final queueProvider = QueueProvider()
        ..setQueue(const <TrackModel>[
          TrackModel(
            id: 'trk_1',
            title: 'Sub-Atmospheric Entry',
            artistId: 'art_1',
            artistName: 'Kaelen Vance',
            audioUrl: 'https://cdn.cadence.local/sub.mp3',
            durationSeconds: 245,
          ),
        ]);
      final playlistProvider = PlaylistProvider(
        repository: _FakePlaylistRepository(),
        readAccessToken: () async => 'valid-jwt',
      );
      await playlistProvider.loadPlaylists();

      final contextProvider = MusicContextProvider(
        queueProvider: queueProvider,
        playlistProvider: playlistProvider,
      );
      final snapshot = contextProvider.captureSnapshot();

      expect(snapshot.queueTrackIds, <String>['trk_1']);
      expect(snapshot.savedPlaylistNames, <String>[
        'Deep Work',
        'Evening Chill',
      ]);
      expect(snapshot.localTrackCount, isNull);
      expect(snapshot.onlineTrackCount, isNull);
    },
  );
}
