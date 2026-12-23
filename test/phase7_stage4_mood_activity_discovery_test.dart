import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_recommendation_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/assistant_response_model.dart';
import 'package:cadence_ai/features/ai_assistant/models/mood_activity_model.dart';
import 'package:cadence_ai/features/ai_assistant/providers/assistant_provider.dart';
import 'package:cadence_ai/features/ai_assistant/repositories/assistant_repository.dart';
import 'package:cadence_ai/features/ai_assistant/screens/mood_activity_discovery_screen.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Phase74FakeRepository extends AssistantRepository {
  bool returnEmpty = false;
  String? lastMood;
  String? lastActivity;

  @override
  Future<MoodActivityDiscoveryResult> fetchMoodActivityDiscovery({
    required String accessToken,
    String? mood,
    String? activity,
    int limit = 10,
    int page = 1,
  }) async {
    lastMood = mood;
    lastActivity = activity;
    if (returnEmpty) {
      return const MoodActivityDiscoveryResult(
        collectionTitle: 'Stillness & Relief',
        collectionSubtitle: 'Gentle soundscapes to ease stress.',
        suggestedGenres: <String>['Ambient', 'Chill'],
        items: <AssistantRecommendationItem>[],
        emptyMessage: 'No playable tracks are currently available.',
      );
    }
    return MoodActivityDiscoveryResult(
      selectedMoodId: mood,
      selectedActivityId: activity,
      collectionTitle: mood != null && activity != null
          ? '${mood.toUpperCase()} ${activity.toUpperCase()} Mix'
          : 'Curated Mood Mix',
      collectionSubtitle: 'Tailored to your selection',
      suggestedGenres: const <String>['Ambient', 'Lo-Fi'],
      targetBpmMin: 75,
      targetBpmMax: 115,
      items: const <AssistantRecommendationItem>[
        AssistantRecommendationItem(
          track: AssistantRecommendedTrack(
            id: 'trk_mood_1',
            title: 'Still Water',
            artistId: 'art_1',
            artistName: 'Lina Sol',
            audioUrl: 'https://cdn.cadence.local/still.mp3',
            durationSeconds: 210,
            bpm: 78,
          ),
          score: 1.9,
          reason: 'Matched from the Cadence catalogue',
        ),
      ],
      totalCount: 1,
    );
  }
}

class _SpyPlayerProvider extends PlayerProvider {
  _SpyPlayerProvider() : super(queueProvider: QueueProvider());

  TrackModel? lastPlayedTrack;

  @override
  Future<void> playTrack(
    TrackModel track, {
    List<TrackModel>? queue,
    int? queueIndex,
    String? contextLabel,
  }) async {
    lastPlayedTrack = track;
    notifyListeners();
  }
}

void main() {
  testWidgets(
    'renders all 8 moods and 8 activities, updates selection, and plays recommended track',
    (tester) async {
      final repo = _Phase74FakeRepository();
      final assistantProvider = AssistantProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );
      final spyPlayer = _SpyPlayerProvider();

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AssistantProvider>.value(
              value: assistantProvider,
            ),
            ChangeNotifierProvider<PlayerProvider>.value(value: spyPlayer),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: MoodActivityDiscoveryScreen(provider: assistantProvider),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify all 8 moods and all 8 activities are rendered
      for (final mood in MoodDiscoveryOption.all) {
        expect(find.byKey(Key('mood_chip_${mood.id}')), findsOneWidget);
      }
      for (final activity in ActivityDiscoveryOption.all) {
        expect(find.byKey(Key('activity_chip_${activity.id}')), findsOneWidget);
      }

      // Select Focused mood + Studying activity
      await tester.tap(find.byKey(const Key('mood_chip_focused')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('activity_chip_studying')));
      await tester.pumpAndSettle();

      expect(repo.lastMood, 'focused');
      expect(repo.lastActivity, 'studying');
      expect(find.text('Still Water'), findsOneWidget);

      // Tap play -> invokes PlayerProvider.playTrack
      await tester.ensureVisible(
        find.byKey(const Key('mood_play_track_trk_mood_1')),
      );
      await tester.tap(find.byKey(const Key('mood_play_track_trk_mood_1')));
      await tester.pumpAndSettle();
      expect(spyPlayer.lastPlayedTrack?.id, 'trk_mood_1');
    },
  );

  testWidgets('renders honest empty state when no playable tracks match', (
    tester,
  ) async {
    final repo = _Phase74FakeRepository()..returnEmpty = true;
    final assistantProvider = AssistantProvider(
      repository: repo,
      readAccessToken: () async => 'valid-jwt',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: MoodActivityDiscoveryScreen(
          provider: assistantProvider,
          initialMoodId: 'calm',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('mood_discovery_empty_state')), findsOneWidget);
    expect(
      find.text('No playable tracks are currently available.'),
      findsOneWidget,
    );
  });
}
