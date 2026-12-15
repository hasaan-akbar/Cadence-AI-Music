import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/theme/app_theme.dart';
import 'package:cadence_ai/features/ai_playlist/models/playlist_generation_model.dart';
import 'package:cadence_ai/features/ai_playlist/providers/ai_playlist_provider.dart';
import 'package:cadence_ai/features/ai_playlist/repositories/ai_playlist_repository.dart';
import 'package:cadence_ai/features/ai_playlist/screens/ai_playlist_generator_screen.dart';
import 'package:cadence_ai/features/music_player/providers/queue_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeAiPlaylistRepository extends AiPlaylistRepository {
  _FakeAiPlaylistRepository({this.failNext = false, this.returnEmpty = false});

  bool failNext;
  bool returnEmpty;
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
      throw const NetworkException(
        'Backend playlist proposal service unavailable.',
      );
    }

    if (returnEmpty) {
      return request.copyWith(
        proposalId: 'prop_empty',
        title: '${request.mood} Proposal',
        tracks: const <GeneratedTrackItem>[],
        generatedTrackIds: const <String>[],
        totalDurationSeconds: 0,
        warnings: const <String>[
          'No tracks matched strict lossless + stems filters.',
        ],
      );
    }

    return request.copyWith(
      proposalId: 'prop_1',
      title: 'Deep Focus — Curated Proposal',
      description: 'Curated from verified catalogue tracks.',
      tracks: const <GeneratedTrackItem>[
        GeneratedTrackItem(
          id: 'trk_1',
          title: 'Midnight Focus',
          artistId: 'art_1',
          artistName: 'Kaelen Vance',
          audioUrl: 'https://cdn.cadence.local/midnight.mp3',
          durationSeconds: 240,
          bpm: 112,
          isLossless: true,
          isInstrumental: true,
          matchReason: 'Matches Focus mood',
        ),
        GeneratedTrackItem(
          id: 'trk_2',
          title: 'Vector Horizon',
          artistId: 'art_2',
          artistName: 'Lyra Collective',
          audioUrl: 'https://cdn.cadence.local/vector.mp3',
          durationSeconds: 210,
          bpm: 118,
          isLossless: true,
          isInstrumental: true,
          matchReason: 'Matches prompt keywords',
        ),
      ],
      generatedTrackIds: const <String>['trk_1', 'trk_2'],
      totalDurationSeconds: 450,
    );
  }
}

Widget _wrapGenerator({
  required AiPlaylistProvider provider,
  QueueProvider? queueProvider,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AiPlaylistProvider>.value(value: provider),
      if (queueProvider != null)
        ChangeNotifierProvider<QueueProvider>.value(value: queueProvider),
    ],
    child: MaterialApp(
      theme: AppTheme.darkTheme,
      home: AiPlaylistGeneratorScreen(provider: provider),
    ),
  );
}

Future<void> _scrollMainListTo(WidgetTester tester, Finder target) async {
  final listFinder = find.byType(ListView).first;
  for (var attempt = 0; attempt < 12; attempt++) {
    if (target.evaluate().isNotEmpty) {
      final dy = tester.getCenter(target).dy;
      if (dy >= 72 && dy <= 540) {
        return;
      }
      await tester.drag(listFinder, Offset(0, dy > 540 ? -220 : 220));
      await tester.pumpAndSettle();
    } else {
      await tester.drag(listFinder, const Offset(0, -240));
      await tester.pumpAndSettle();
    }
  }
}

void main() {
  testWidgets(
    'shows honest idle state without fake tracks and validates empty prompt before calling backend',
    (tester) async {
      final repo = _FakeAiPlaylistRepository();
      final provider = AiPlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      await tester.pumpWidget(_wrapGenerator(provider: provider));
      await tester.pumpAndSettle();

      // Honest idle preview (never shows fake placeholder tracks!)
      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_idle_preview')),
      );
      expect(find.byKey(const Key('ai_playlist_idle_preview')), findsOneWidget);
      expect(find.text('Ready to Curate'), findsOneWidget);

      // Tap Generate with empty prompt -> blocked by validation
      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_generate_button')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_generate_button')));
      await tester.pumpAndSettle();

      expect(repo.receivedRequests, isEmpty);
      await tester.drag(find.byType(ListView).first, const Offset(0, 700));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('ai_playlist_validation_error')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'sends selected mood, duration, energy arc, and filters to backend, renders real proposal, supports track pruning and queue confirmation',
    (tester) async {
      final repo = _FakeAiPlaylistRepository();
      final provider = AiPlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );
      final queueProvider = QueueProvider();

      await tester.pumpWidget(
        _wrapGenerator(provider: provider, queueProvider: queueProvider),
      );
      await tester.pumpAndSettle();

      // Enter prompt & toggle Liked Artists
      await tester.enterText(
        find.byKey(const Key('ai_playlist_prompt_input')),
        'Late night ambient synthwave coding session',
      );
      await tester.tap(find.byKey(const Key('ai_playlist_chip_liked_artists')));
      await tester.pump();

      // Select Chill mood, 30 Mins preset, Rising Peak arc, Lossless filter
      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_mood_chill')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_mood_chill')));
      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_duration_30')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_duration_30')));
      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_arc_rising')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_arc_rising')));
      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_filter_lossless')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_filter_lossless')));
      await tester.pump();

      // Trigger backend generation
      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_generate_button')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_generate_button')));
      await tester.pumpAndSettle();

      expect(repo.receivedRequests.length, 1);
      final req = repo.receivedRequests.first;
      expect(req.mood, 'Chill');
      expect(req.targetDurationMinutes, 30);
      expect(req.energyArc, PlaylistEnergyArc.rising);
      expect(req.losslessOnly, isTrue);
      expect(req.includeLikedArtists, isTrue);

      // Renders real backend tracks
      expect(
        find.byKey(const Key('ai_playlist_result_preview')),
        findsOneWidget,
      );
      expect(find.text('Deep Focus — Curated Proposal'), findsOneWidget);
      expect(find.text('Midnight Focus'), findsOneWidget);
      expect(find.text('Vector Horizon'), findsOneWidget);

      // Prune 1 track before loading queue (SRS US-11)
      await tester.tap(find.byKey(const Key('ai_playlist_remove_trk_2')));
      await tester.pumpAndSettle();
      expect(find.text('Vector Horizon'), findsNothing);

      // Load Queue requires confirmation (SRS BR-004 / FR-AI-04)
      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_load_queue_button')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_load_queue_button')));
      await tester.pumpAndSettle();
      expect(find.text('Load Proposal to Queue'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ai_playlist_queue_confirm')));
      await tester.pumpAndSettle();

      expect(queueProvider.length, 1);
      expect(queueProvider.queue.first.id, 'trk_1');
    },
  );

  testWidgets(
    'handles empty catalogue match honestly and lets user relax filters and retry',
    (tester) async {
      final repo = _FakeAiPlaylistRepository(returnEmpty: true);
      final provider = AiPlaylistProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      await tester.pumpWidget(_wrapGenerator(provider: provider));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('ai_playlist_prompt_input')),
        'Deep lossless ambient stems',
      );
      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_filter_stems')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_filter_stems')));
      await tester.pump();
      expect(provider.customStemsOnly, isTrue);

      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_generate_button')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_generate_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('ai_playlist_empty_result')), findsOneWidget);
      expect(find.text('No Matching Catalogue Tracks'), findsOneWidget);

      // Relax filters & retry -> returns tracks
      repo.returnEmpty = false;
      await _scrollMainListTo(
        tester,
        find.byKey(const Key('ai_playlist_relax_filters')),
      );
      await tester.tap(find.byKey(const Key('ai_playlist_relax_filters')));
      await tester.pumpAndSettle();

      expect(provider.customStemsOnly, isFalse);
      expect(find.text('Deep Focus — Curated Proposal'), findsOneWidget);
    },
  );

  testWidgets('shows sign-in error state when unauthenticated', (tester) async {
    final unauthRepo = _FakeAiPlaylistRepository();
    final unauthProvider = AiPlaylistProvider(
      repository: unauthRepo,
      readAccessToken: () async => null,
    );

    await tester.pumpWidget(_wrapGenerator(provider: unauthProvider));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('ai_playlist_prompt_input')),
      'Ambient study session',
    );
    await _scrollMainListTo(
      tester,
      find.byKey(const Key('ai_playlist_generate_button')),
    );
    await tester.tap(find.byKey(const Key('ai_playlist_generate_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai_playlist_auth_error')), findsOneWidget);
    expect(find.byKey(const Key('ai_playlist_signin_button')), findsOneWidget);
  });

  testWidgets('shows error state and recovers on network failure retry', (
    tester,
  ) async {
    final failingRepo = _FakeAiPlaylistRepository(failNext: true);
    final failingProvider = AiPlaylistProvider(
      repository: failingRepo,
      readAccessToken: () async => 'valid-jwt',
    );

    await tester.pumpWidget(_wrapGenerator(provider: failingProvider));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('ai_playlist_prompt_input')),
      'Ambient study session',
    );
    await _scrollMainListTo(
      tester,
      find.byKey(const Key('ai_playlist_generate_button')),
    );
    await tester.tap(find.byKey(const Key('ai_playlist_generate_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('ai_playlist_error_state')), findsOneWidget);
    expect(
      find.text('Backend playlist proposal service unavailable.'),
      findsOneWidget,
    );

    await _scrollMainListTo(
      tester,
      find.byKey(const Key('ai_playlist_retry_button')),
    );
    await tester.tap(find.byKey(const Key('ai_playlist_retry_button')));
    await tester.pumpAndSettle();

    expect(find.text('Deep Focus — Curated Proposal'), findsOneWidget);
  });
}
