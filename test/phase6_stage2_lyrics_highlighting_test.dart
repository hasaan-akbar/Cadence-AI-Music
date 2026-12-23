import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_transliteration_models.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/features/lyrics/widgets/lyrics_line_widget.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Stage2FakeLyricsRepository extends LyricsRepository {
  final Map<String, LyricsModel> lyricsByTrack = <String, LyricsModel>{};

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    return lyricsByTrack[trackId];
  }

  @override
  Future<LyricsTransliterationResultModel> transliterateText({
    required LyricsTransliterationRequestModel request,
    required String accessToken,
  }) async {
    final lineCount = request.text.split('\n').length;
    final romanLines = List<String>.generate(
      lineCount,
      (i) => 'roman urdu line ${i + 1}',
    );
    return LyricsTransliterationResultModel(
      originalText: request.text,
      transliteratedText: romanLines.join('\n'),
      sourceScript: 'Urdu',
      targetScript: 'Roman Urdu',
      romanization: 'cadence_standard',
      status: TransliterationStatus.transliterated,
    );
  }
}

LyricsModel _buildLongLyrics(
  String trackId, {
  int count = 40,
  MusicLanguage language = MusicLanguage.english,
}) {
  return LyricsModel(
    trackId: trackId,
    language: language,
    isSynchronized: true,
    lines: List<LyricsLineModel>.generate(
      count,
      (i) => LyricsLineModel(
        startTimeMs: (i + 1) * 3000,
        endTimeMs: (i + 1) * 3000 + 2800,
        text: language == MusicLanguage.urdu
            ? 'چاندنی رات میں دل کی صدا سطر ${i + 1}'
            : 'Synchronized lyric line number ${i + 1} in Cadence AI',
      ),
    ),
  );
}

ScrollController _getScrollController(WidgetTester tester) {
  final scrollView = tester.widget<SingleChildScrollView>(
    find.byKey(const Key('synchronized_lyrics_scroll_view')),
  );
  return scrollView.controller!;
}

void main() {
  group('Phase 6 Stage 2 — Highlighting Tests', () {
    testWidgets(
      'distinguishes active, upcoming, and past lines and updates styling when activeLineIndex changes',
      (tester) async {
        final repo = _Stage2FakeLyricsRepository()
          ..lyricsByTrack['trk_hi'] = _buildLongLyrics('trk_hi', count: 6);
        final provider = LyricsProvider(repository: repo);
        await provider.loadLyrics('trk_hi');
        provider.onPlaybackStatusChanged(PlaybackStatus.playing);
        provider.syncToPosition(const Duration(milliseconds: 6500)); // line 1

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_hi'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final line0 = tester.widget<LyricsLineWidget>(
          find.byKey(const Key('lyrics_line_0')),
        );
        final line1 = tester.widget<LyricsLineWidget>(
          find.byKey(const Key('lyrics_line_1')),
        );
        final line2 = tester.widget<LyricsLineWidget>(
          find.byKey(const Key('lyrics_line_2')),
        );
        final line3 = tester.widget<LyricsLineWidget>(
          find.byKey(const Key('lyrics_line_3')),
        );

        // Past line (0), Active line (1), Upcoming line (2), Future line (3)
        expect(line0.isPast, isTrue);
        expect(line0.isActive, isFalse);
        expect(line0.isUpcoming, isFalse);

        expect(line1.isActive, isTrue);
        expect(line1.isUpcoming, isFalse);
        expect(line1.isPast, isFalse);

        expect(line2.isUpcoming, isTrue);
        expect(line2.isActive, isFalse);
        expect(line2.isPast, isFalse);

        expect(line3.isActive, isFalse);
        expect(line3.isUpcoming, isFalse);
        expect(line3.isPast, isFalse);

        // Verify actual rendered opacity values on AnimatedOpacity descendants
        final opacity0 = tester
            .widget<AnimatedOpacity>(
              find.descendant(
                of: find.byKey(const Key('lyrics_line_0')),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity;
        final opacity1 = tester
            .widget<AnimatedOpacity>(
              find.descendant(
                of: find.byKey(const Key('lyrics_line_1')),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity;
        final opacity2 = tester
            .widget<AnimatedOpacity>(
              find.descendant(
                of: find.byKey(const Key('lyrics_line_2')),
                matching: find.byType(AnimatedOpacity),
              ),
            )
            .opacity;

        expect(opacity1, 1.0); // Active
        expect(opacity2, 0.88); // Upcoming
        expect(opacity0, 0.48); // Past (still readable)

        // Advance active line to line 2
        provider.syncToPosition(const Duration(milliseconds: 9500));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<LyricsLineWidget>(find.byKey(const Key('lyrics_line_1')))
              .isPast,
          isTrue,
        );
        expect(
          tester
              .widget<LyricsLineWidget>(find.byKey(const Key('lyrics_line_2')))
              .isActive,
          isTrue,
        );
        expect(
          tester
              .widget<LyricsLineWidget>(find.byKey(const Key('lyrics_line_3')))
              .isUpcoming,
          isTrue,
        );
      },
    );

    testWidgets(
      'highlighting works seamlessly in Urdu (RTL) and Roman Urdu (LTR) without breaking active index',
      (tester) async {
        final repo = _Stage2FakeLyricsRepository()
          ..lyricsByTrack['trk_ur'] = _buildLongLyrics(
            'trk_ur',
            count: 5,
            language: MusicLanguage.urdu,
          );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'valid-jwt',
        );
        await provider.loadLyrics('trk_ur');
        provider.onPlaybackStatusChanged(PlaybackStatus.playing);
        provider.syncToPosition(const Duration(milliseconds: 6500)); // line 1

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_ur'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final urduActive = tester.widget<LyricsLineWidget>(
          find.byKey(const Key('lyrics_line_1')),
        );
        final urduUpcoming = tester.widget<LyricsLineWidget>(
          find.byKey(const Key('lyrics_line_2')),
        );
        expect(urduActive.isActive, isTrue);
        expect(urduActive.textDirection, TextDirection.rtl);
        expect(urduUpcoming.isUpcoming, isTrue);
        expect(urduUpcoming.textDirection, TextDirection.rtl);

        // Switch to Roman Urdu (LTR)
        await provider.setUrduSynchronizedScript(useRomanUrdu: true);
        await tester.pumpAndSettle();

        final romanActive = tester.widget<LyricsLineWidget>(
          find.byKey(const Key('lyrics_line_1')),
        );
        final romanUpcoming = tester.widget<LyricsLineWidget>(
          find.byKey(const Key('lyrics_line_2')),
        );
        expect(romanActive.isActive, isTrue);
        expect(romanActive.textDirection, TextDirection.ltr);
        expect(romanUpcoming.isUpcoming, isTrue);
        expect(romanUpcoming.textDirection, TextDirection.ltr);
      },
    );
  });

  group('Phase 6 Stage 2 — Auto-Scroll & Seeking Tests', () {
    testWidgets(
      'auto-scrolls smoothly on active line changes, handles forward/backward seek, long lyrics, and final line without overflow',
      (tester) async {
        final repo = _Stage2FakeLyricsRepository()
          ..lyricsByTrack['trk_long'] = _buildLongLyrics('trk_long', count: 40);
        final provider = LyricsProvider(repository: repo);
        await provider.loadLyrics('trk_long');
        provider.onPlaybackStatusChanged(PlaybackStatus.playing);
        provider.syncToPosition(const Duration(milliseconds: 3500)); // line 0

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_long'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final controller = _getScrollController(tester);
        final initialOffset = controller.offset;

        // Forward seek to line 20 (63000ms) -> scrolls down significantly
        provider.syncToPosition(
          const Duration(milliseconds: 63500),
          isSeek: true,
        );
        await tester.pumpAndSettle();
        final midOffset = controller.offset;
        expect(midOffset, greaterThan(initialOffset + 100));

        // Repeated update within the SAME active line (line 20) does NOT scroll again
        provider.syncToPosition(const Duration(milliseconds: 64200));
        await tester.pumpAndSettle();
        expect(controller.offset, closeTo(midOffset, 1.0));

        // Forward seek to final lyric line (line 39 -> 120000ms) without overflow
        provider.syncToPosition(
          const Duration(milliseconds: 120500),
          isSeek: true,
        );
        await tester.pumpAndSettle();
        final endOffset = controller.offset;
        expect(endOffset, greaterThan(midOffset));
        expect(endOffset, lessThanOrEqualTo(controller.position.maxScrollExtent));
        expect(
          tester
              .widget<LyricsLineWidget>(find.byKey(const Key('lyrics_line_39')))
              .isActive,
          isTrue,
        );

        // Backward seek to line 2 (9000ms) -> scrolls back up
        provider.syncToPosition(
          const Duration(milliseconds: 9500),
          isSeek: true,
        );
        await tester.pumpAndSettle();
        expect(controller.offset, lessThan(midOffset));
        expect(
          tester
              .widget<LyricsLineWidget>(find.byKey(const Key('lyrics_line_2')))
              .isActive,
          isTrue,
        );
      },
    );
  });

  group('Phase 6 Stage 2 — Manual Scrolling & Resume Auto-Scroll Tests', () {
    testWidgets(
      'manual scrolling pauses auto-scroll while keeping highlight active, shows Resume Auto-Scroll, and resumes following on tap',
      (tester) async {
        final repo = _Stage2FakeLyricsRepository()
          ..lyricsByTrack['trk_man'] = _buildLongLyrics('trk_man', count: 35);
        final provider = LyricsProvider(repository: repo);
        await provider.loadLyrics('trk_man');
        provider.onPlaybackStatusChanged(PlaybackStatus.playing);
        provider.syncToPosition(const Duration(milliseconds: 3500)); // line 0

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_man'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('lyrics_resume_auto_scroll_button')),
          findsNothing,
        );

        // User manually drags scroll view down
        await tester.drag(
          find.byKey(const Key('synchronized_lyrics_scroll_view')),
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();

        final controller = _getScrollController(tester);
        final manualOffset = controller.offset;
        expect(manualOffset, greaterThan(100));

        // Resume Auto-Scroll button appears
        expect(
          find.byKey(const Key('lyrics_resume_auto_scroll_button')),
          findsOneWidget,
        );
        expect(find.text('Resume Auto-Scroll'), findsOneWidget);

        // Active line advances to line 15 (48000ms) while manual scroll is active:
        // Highlight MUST still update, while scroll offset stays at manual position!
        provider.syncToPosition(const Duration(milliseconds: 48500));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<LyricsLineWidget>(find.byKey(const Key('lyrics_line_15')))
              .isActive,
          isTrue,
        );
        expect(controller.offset, closeTo(manualOffset, 1.0));

        // Tapping Resume Auto-Scroll smoothly moves to line 15 and hides button
        await tester.tap(
          find.byKey(const Key('lyrics_resume_auto_scroll_button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('lyrics_resume_auto_scroll_button')),
          findsNothing,
        );
        final resumedOffset = controller.offset;
        expect(resumedOffset, greaterThan(manualOffset));

        // Subsequent active line change (line 28 -> 87000ms) resumes auto-following
        provider.syncToPosition(const Duration(milliseconds: 87500));
        await tester.pumpAndSettle();
        expect(controller.offset, greaterThan(resumedOffset));
      },
    );
  });

  group('Phase 6 Stage 2 — Playback State, Track Change & Lifecycle Tests', () {
    testWidgets(
      'pausing does not re-animate scroll, resuming restores following, track change resets manual scroll, and dispose cleans up',
      (tester) async {
        final repo = _Stage2FakeLyricsRepository()
          ..lyricsByTrack['trk_a'] = _buildLongLyrics('trk_a', count: 30)
          ..lyricsByTrack['trk_b'] = _buildLongLyrics('trk_b', count: 30);
        final provider = LyricsProvider(repository: repo);
        await provider.loadLyrics('trk_a');
        provider.onPlaybackStatusChanged(PlaybackStatus.playing);
        provider.syncToPosition(const Duration(milliseconds: 30500)); // line 9

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_a'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final controller = _getScrollController(tester);
        final playingOffset = controller.offset;
        expect(playingOffset, greaterThan(50));

        // Pause playback: stray ticks keep highlight and offset completely steady
        provider.onPlaybackStatusChanged(PlaybackStatus.paused);
        provider.syncToPosition(const Duration(milliseconds: 60000));
        await tester.pumpAndSettle();
        expect(controller.offset, closeTo(playingOffset, 1.0));
        expect(
          tester
              .widget<LyricsLineWidget>(find.byKey(const Key('lyrics_line_9')))
              .isActive,
          isTrue,
        );

        // Resume playback and advance to line 18 (57000ms) -> auto-scroll resumes
        provider.onPlaybackStatusChanged(PlaybackStatus.playing);
        provider.syncToPosition(const Duration(milliseconds: 57500));
        await tester.pumpAndSettle();
        expect(controller.offset, greaterThan(playingOffset));

        // Manually scroll away, then switch track -> manual scroll state resets
        await tester.drag(
          find.byKey(const Key('synchronized_lyrics_scroll_view')),
          const Offset(0, -300),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('lyrics_resume_auto_scroll_button')),
          findsOneWidget,
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_b'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Track B resets manual-scroll state and starts cleanly at top
        expect(
          find.byKey(const Key('lyrics_resume_auto_scroll_button')),
          findsNothing,
        );

        // Dispose screen cleanly with zero errors
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pumpAndSettle();
      },
    );
  });
}
