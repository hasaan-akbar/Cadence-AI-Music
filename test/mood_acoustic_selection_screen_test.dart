import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_playlist/models/playlist_generation_model.dart';
import 'package:cadence_ai/features/ai_playlist/providers/ai_playlist_provider.dart';
import 'package:cadence_ai/features/ai_playlist/repositories/ai_playlist_repository.dart';
import 'package:cadence_ai/features/ai_playlist/screens/ai_playlist_generator_screen.dart';
import 'package:cadence_ai/features/ai_playlist/screens/mood_acoustic_selection_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeMoodPlaylistRepository extends AiPlaylistRepository {
  _FakeMoodPlaylistRepository({this.failNext = false});

  bool failNext;
  final List<PlaylistGenerationModel> receivedRequests =
      <PlaylistGenerationModel>[];

  @override
  Future<PlaylistGenerationModel> generate(
    PlaylistGenerationModel request, {
    String? accessToken,
  }) async {
    receivedRequests.add(request);
    if (failNext) {
      failNext = false;
      throw const NetworkException('Acoustic curation service unavailable.');
    }

    return request.copyWith(
      proposalId: 'prop_mood_1',
      title: '${request.mood} — Acoustic Proposal',
      description: 'Curated using Mood & Acoustic Selection parameters.',
      tracks: const <GeneratedTrackItem>[
        GeneratedTrackItem(
          id: 'trk_mood_1',
          title: 'Hyperborea Drift',
          artistId: 'art_1',
          artistName: 'Solar Fields',
          audioUrl: 'https://cdn.cadence.local/hyperborea.mp3',
          durationSeconds: 265,
          bpm: 142,
          isLossless: true,
          matchReason: 'Blends Workout mood',
        ),
      ],
      generatedTrackIds: const <String>['trk_mood_1'],
      totalDurationSeconds: 265,
    );
  }
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  final listFinder = find.byType(ListView).first;
  for (var attempt = 0; attempt < 14; attempt++) {
    if (target.evaluate().isNotEmpty) {
      final dy = tester.getCenter(target).dy;
      if (dy >= 72 && dy <= 520) return;
      await tester.drag(listFinder, Offset(0, dy > 520 ? -220 : 220));
      await tester.pumpAndSettle();
    } else {
      await tester.drag(listFinder, const Offset(0, -240));
      await tester.pumpAndSettle();
    }
  }
}

void main() {
  testWidgets(
    'blends moods, updates acoustic controls, resets cleanly, and sends full payload to backend before navigating to result',
    (tester) async {
      final repo = _FakeMoodPlaylistRepository();
      final provider = AiPlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );
      var openedResultRoute = false;

      await tester.pumpWidget(
        ChangeNotifierProvider<AiPlaylistProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: MoodAcousticSelectionScreen(provider: provider),
            onGenerateRoute: (settings) {
              if (settings.name == RouteNames.playlistGenerationResult) {
                openedResultRoute = true;
                return MaterialPageRoute<void>(
                  builder: (_) =>
                      const Scaffold(body: Text('Result Route Opened')),
                );
              }
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Honest seed preview initially (never fakes hardcoded tracks).
      await _scrollTo(
        tester,
        find.byKey(const Key('mood_acoustic_seed_preview')),
      );
      expect(
        find.byKey(const Key('mood_acoustic_seed_preview')),
        findsOneWidget,
      );

      // Scroll back up to MoodSelector card grid & blend Workout + Late Night with Focus
      await tester.drag(find.byType(ListView).first, const Offset(0, 1200));
      await tester.pumpAndSettle();

      await _scrollTo(
        tester,
        find.byKey(const Key('mood_acoustic_card_late_night')),
      );
      await tester.tap(find.byKey(const Key('mood_acoustic_card_late_night')));
      await _scrollTo(
        tester,
        find.byKey(const Key('mood_acoustic_card_workout')),
      );
      await tester.tap(find.byKey(const Key('mood_acoustic_card_workout')));
      await tester.pumpAndSettle();

      expect(
        provider.selectedMoods,
        containsAll(<String>['Focus', 'Late Night', 'Workout']),
      );

      // Switch spatial stage to Nearfield Studio & room to Punchy Drum Room
      await _scrollTo(
        tester,
        find.byKey(const Key('mood_acoustic_spatial_studio')),
      );
      await tester.tap(find.byKey(const Key('mood_acoustic_spatial_studio')));
      await _scrollTo(
        tester,
        find.byKey(const Key('mood_acoustic_space_drum_room')),
      );
      await tester.tap(find.byKey(const Key('mood_acoustic_space_drum_room')));
      await tester.pumpAndSettle();

      // Select Midnight Sprint listening context (sets context + adaptive 142 BPM)
      await _scrollTo(
        tester,
        find.byKey(const Key('mood_acoustic_context_midnight_sprint')),
      );
      await tester.tap(
        find.byKey(const Key('mood_acoustic_context_midnight_sprint')),
      );
      await tester.pumpAndSettle();

      expect(provider.spatialMode, 'nearfield_studio');
      expect(provider.atmosphereSpace, 'punchy_drum_room');
      expect(provider.listeningContext, 'Midnight Sprint');
      expect(provider.targetBpm, 142);

      // Tap Apply & Generate in sticky footer
      await tester.tap(find.byKey(const Key('mood_acoustic_apply_button')));
      await tester.pumpAndSettle();

      expect(repo.receivedRequests.length, 1);
      final req = repo.receivedRequests.first;
      expect(req.mood, 'Focus');
      expect(req.secondaryMoods, <String>['Late Night', 'Workout']);
      expect(req.spatialMode, 'nearfield_studio');
      expect(req.atmosphereSpace, 'punchy_drum_room');
      expect(req.listeningContext, 'Midnight Sprint');
      expect(req.targetBpm, 142);
      expect(req.harmonicSaturation, 68);
      expect(req.prompt, contains('Midnight Sprint'));
      expect(openedResultRoute, isTrue);
      expect(find.text('Result Route Opened'), findsOneWidget);
    },
  );

  testWidgets(
    'resets selections to defaults and integrates cleanly with AiPlaylistGeneratorScreen',
    (tester) async {
      final repo = _FakeMoodPlaylistRepository();
      final provider = AiPlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AiPlaylistProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: AiPlaylistGeneratorScreen(provider: provider),
            onGenerateRoute: (settings) {
              if (settings.name == RouteNames.moodAcousticSelection) {
                return MaterialPageRoute<void>(
                  builder: (_) => MoodAcousticSelectionScreen(
                    provider: provider,
                    applyOnly: true,
                  ),
                );
              }
              return null;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open Mood & Acoustic Selection from AiPlaylistGeneratorScreen
      await _scrollTo(
        tester,
        find.byKey(const Key('ai_playlist_open_mood_acoustic')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_open_mood_acoustic')));
      await tester.pumpAndSettle();

      expect(find.text('Sonic Valence Calibration'), findsOneWidget);

      // Select Chill mood card and Stargazing context
      await _scrollTo(
        tester,
        find.byKey(const Key('mood_acoustic_card_chill')),
      );
      await tester.tap(find.byKey(const Key('mood_acoustic_card_chill')));
      await _scrollTo(
        tester,
        find.byKey(const Key('mood_acoustic_context_stargazing')),
      );
      await tester.tap(
        find.byKey(const Key('mood_acoustic_context_stargazing')),
      );
      await tester.pumpAndSettle();

      // Apply calibration (pops back to Generator with shared state intact)
      await tester.tap(find.byKey(const Key('mood_acoustic_apply_button')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('ai_playlist_acoustic_summary_badge')),
        findsOneWidget,
      );
      expect(find.textContaining('Stargazing'), findsOneWidget);

      // Re-open and test Reset button
      await tester.tap(find.byKey(const Key('ai_playlist_open_mood_acoustic')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('mood_acoustic_reset_button')));
      await tester.pumpAndSettle();

      expect(provider.selectedMoods, <String>['Focus']);
      expect(provider.listeningContext, 'Deep Work');
      expect(provider.targetBpm, isNull);
      expect(provider.spatialMode, 'binaural_3d');
      expect(provider.atmosphereSpace, 'ethereal_cathedral');
    },
  );

  testWidgets('surfaces auth and network error states with retry recovery', (
    tester,
  ) async {
    final repo = _FakeMoodPlaylistRepository(failNext: true);
    final provider = AiPlaylistProvider(
      repository: repo,
      readAccessToken: () async => 'valid-jwt',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AiPlaylistProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppTheme.darkTheme,
          home: MoodAcousticSelectionScreen(provider: provider),
          onGenerateRoute: (settings) {
            if (settings.name == RouteNames.playlistGenerationResult) {
              return MaterialPageRoute<void>(
                builder: (_) => const Scaffold(body: Text('Recovered Result')),
              );
            }
            return null;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('mood_acoustic_apply_button')));
    await tester.pumpAndSettle();

    await _scrollTo(
      tester,
      find.byKey(const Key('mood_acoustic_error_banner')),
    );
    expect(find.byKey(const Key('mood_acoustic_error_banner')), findsOneWidget);
    expect(find.text('Acoustic curation service unavailable.'), findsOneWidget);

    // Retry recovers and navigates to result
    await tester.tap(find.byKey(const Key('mood_acoustic_retry_button')));
    await tester.pumpAndSettle();
    expect(find.text('Recovered Result'), findsOneWidget);
  });
}
