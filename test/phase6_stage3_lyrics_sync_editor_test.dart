import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/models/user_lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/lyrics_sync_editor_screen.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_sync_editor_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Stage3FakeLyricsRepository extends LyricsRepository {
  int updateCalls = 0;
  UserLyricsDraft? lastUpdatedDraft;
  Exception? nextUpdateError;
  UserLyricsModel? serverLatest;

  @override
  Future<UserLyricsModel> updateUserLyrics({
    required String lyricsId,
    required UserLyricsDraft draft,
    required String accessToken,
  }) async {
    updateCalls++;
    lastUpdatedDraft = draft;
    if (nextUpdateError != null) {
      final err = nextUpdateError!;
      nextUpdateError = null;
      throw err;
    }
    final now = DateTime.utc(2026, 12, 22, 16, 0);
    final updated = UserLyricsModel(
      id: lyricsId,
      userId: 'user_1',
      title: draft.title,
      artist: draft.artist,
      album: draft.album,
      lyricsText: draft.lyricsText,
      originalLyricsText: draft.originalLyricsText ?? draft.lyricsText,
      transliteratedLyricsText: draft.transliteratedLyricsText,
      languageCode: draft.languageCode,
      nativeLanguageName: draft.nativeLanguageName,
      script: draft.script,
      textDirection: draft.textDirection,
      romanization: draft.romanization,
      lyricsSource: draft.lyricsSource,
      isAiGenerated: draft.lyricsSource == 'ai_generated',
      isUserCreated: draft.lyricsSource == 'user_created',
      isEdited: true,
      isFavorite: draft.isFavorite,
      tags: draft.tags,
      syncedLines: draft.syncedLines,
      createdAt: now,
      updatedAt: now,
      version: (draft.version ?? 1) + 1,
    );
    serverLatest = updated;
    return updated;
  }

  @override
  Future<UserLyricsModel> getUserLyricsById({
    required String lyricsId,
    required String accessToken,
  }) async {
    return serverLatest!;
  }
}

UserLyricsModel _makePersonalSyncedLyrics({
  String source = 'user_created',
  String languageCode = 'en',
  String script = 'Latin',
  String direction = 'ltr',
}) {
  final now = DateTime.utc(2026, 12, 22, 15, 0);
  return UserLyricsModel(
    id: 'uly_sync_edit_1',
    userId: 'user_1',
    title: languageCode == 'ur' ? 'چاندنی رات' : 'Midnight Pulse',
    artist: 'Cadence Artist',
    lyricsText: '[00:05.00]Line 1\n[00:10.00]Line 2\n[00:15.00]Line 3',
    originalLyricsText: '[00:05.00]Line 1\n[00:10.00]Line 2\n[00:15.00]Line 3',
    languageCode: languageCode,
    nativeLanguageName: languageCode == 'ur' ? 'اردو' : 'English',
    script: script,
    textDirection: direction,
    lyricsSource: source,
    syncedLines: <UserLyricsSyncedLineModel>[
      UserLyricsSyncedLineModel(
        lineIndex: 0,
        text: languageCode == 'ur' ? 'دل کی بات سنو' : 'First synchronized line',
        startTimeMs: 5000,
        endTimeMs: 9000,
      ),
      UserLyricsSyncedLineModel(
        lineIndex: 1,
        text: languageCode == 'ur' ? 'رات کی خاموشی میں' : 'Second synchronized line',
        startTimeMs: 10000,
        endTimeMs: 14000,
      ),
      UserLyricsSyncedLineModel(
        lineIndex: 2,
        text: languageCode == 'ur' ? 'چاندنی بکھر گئی' : 'Third synchronized line',
        startTimeMs: 15000,
        endTimeMs: 19000,
      ),
    ],
    createdAt: now,
    updatedAt: now,
    version: 1,
  );
}

void main() {
  group('Phase 6 Stage 3 — Individual Timing Adjustment Tests', () {
    test('selects line, shifts forward/backward, prevents negative timestamps, syncs to playback, and resets line', () {
      final controller = LyricsSyncEditorController(
        title: 'Midnight Pulse',
        sourceTrackId: 'trk_1',
        userLyrics: _makePersonalSyncedLyrics(),
      );

      // Select line 1 (10000ms)
      controller.selectLine(1);
      expect(controller.selectedIndex, 1);

      // Shift forward +100ms (default step)
      controller.adjustSelectedLine(100);
      expect(controller.editedLines[1].startTimeMs, 10100);
      expect(controller.originalLines[1].startTimeMs, 10000); // Original untouched!
      expect(controller.hasUnsavedChanges, isTrue);

      // Fine adjustment -50ms
      controller.setStepMs(50);
      controller.adjustSelectedLine(-50);
      expect(controller.editedLines[1].startTimeMs, 10050);

      // Prevent negative timestamp on line 0
      controller.selectLine(0);
      controller.adjustSelectedLine(-99999);
      expect(controller.editedLines[0].startTimeMs, 0);

      // Sync selected line to actual playback position
      controller.selectLine(1);
      controller.syncSelectedToPosition(
        const Duration(milliseconds: 11250),
        activePlaybackTrackId: 'trk_1',
      );
      expect(controller.editedLines[1].startTimeMs, 11250);

      // Reset selected line restores original 10000ms
      controller.resetSelectedLine();
      expect(controller.editedLines[1].startTimeMs, 10000);
      expect(controller.isLineModified(1), isFalse);

      controller.dispose();
    });

    test('track change guard prevents syncing edits when a different track is playing', () {
      final controller = LyricsSyncEditorController(
        title: 'Midnight Pulse',
        sourceTrackId: 'trk_1',
        userLyrics: _makePersonalSyncedLyrics(),
      );
      controller.selectLine(1);
      controller.syncSelectedToPosition(
        const Duration(milliseconds: 12000),
        activePlaybackTrackId: 'trk_other',
      );
      expect(controller.editedLines[1].startTimeMs, 10000); // Unchanged!
      expect(controller.errorMessage, isNotNull);
      controller.dispose();
    });
  });

  group('Phase 6 Stage 3 — Batch Editing & Undo Tests', () {
    test('applies positive/negative batch offsets, preserves relative timing & unselected lines, and undoes batch', () {
      final controller = LyricsSyncEditorController(
        title: 'Midnight Pulse',
        userLyrics: _makePersonalSyncedLyrics(),
      );

      controller.setBatchMode(true);
      controller.toggleBatchLine(0);
      controller.toggleBatchLine(2);
      expect(controller.batchSelectedIndices, containsAll(<int>[0, 2]));

      // Positive batch shift +500ms -> lines 0 & 2 shift; line 1 untouched
      controller.applyBatchOffset(500);
      expect(controller.editedLines[0].startTimeMs, 5500);
      expect(controller.editedLines[1].startTimeMs, 10000); // Unselected untouched
      expect(controller.editedLines[2].startTimeMs, 15500);
      expect(
        controller.editedLines[2].startTimeMs -
            controller.editedLines[0].startTimeMs,
        10000, // Relative timing preserved
      );

      // Negative batch shift beyond 0ms clamps uniformly to preserve relative timing
      controller.applyBatchOffset(-10000);
      expect(controller.editedLines[0].startTimeMs, 0);
      expect(controller.editedLines[2].startTimeMs, 10000);
      expect(controller.editedLines[1].startTimeMs, 10000);

      // Undo reverts the negative batch shift in one step
      controller.undo();
      expect(controller.editedLines[0].startTimeMs, 5500);
      expect(controller.editedLines[2].startTimeMs, 15500);

      // Reset All restores every line to original
      controller.resetAll();
      expect(controller.hasUnsavedChanges, isFalse);
      expect(controller.editedLines[0].startTimeMs, 5000);
      expect(controller.editedLines[2].startTimeMs, 15000);

      controller.dispose();
    });
  });

  group('Phase 6 Stage 3 — Synchronization Preview & Ordering Tests', () {
    test('preview uses modified timestamps for active line, forward/backward seek, duplicates, and untimed lines', () {
      final controller = LyricsSyncEditorController(
        title: 'Preview Song',
        trackLyrics: const LyricsModel(
          trackId: 'trk_p',
          isSynchronized: true,
          lines: <LyricsLineModel>[
            LyricsLineModel(startTimeMs: 5000, endTimeMs: 9000, text: 'Line 1'),
            LyricsLineModel(startTimeMs: 10000, endTimeMs: 14000, text: 'Line 2'),
            LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: 'Untimed note'),
            LyricsLineModel(startTimeMs: 15000, endTimeMs: 19000, text: 'Line 4'),
          ],
        ),
      );

      // Before edit: at 9500ms, Line 1 (index 0) is active
      expect(
        controller.evaluatePreview(const Duration(milliseconds: 9500)).activeLineIndex,
        0,
      );

      // Move Line 2 earlier by -1000ms (10000 -> 9000ms)
      controller.selectLine(1);
      controller.adjustSelectedLine(-1000);
      expect(controller.editedLines[1].startTimeMs, 9000);

      // Now at 9500ms, Line 2 (index 1) is immediately active!
      expect(
        controller.evaluatePreview(const Duration(milliseconds: 9500)).activeLineIndex,
        1,
      );

      // Forward seek to 16000ms -> Line 4 (index 3), skipping untimed index 2 safely
      expect(
        controller.evaluatePreview(const Duration(milliseconds: 16000)).activeLineIndex,
        3,
      );

      // Backward seek to 6000ms -> Line 1 (index 0)
      expect(
        controller.evaluatePreview(const Duration(milliseconds: 6000)).activeLineIndex,
        0,
      );

      // Duplicate timestamp (move Line 2 to 5000ms) remains deterministic without reordering text
      controller.adjustSelectedLine(-4000);
      expect(controller.editedLines[1].startTimeMs, 5000);
      expect(
        controller.evaluatePreview(const Duration(milliseconds: 5000)).activeLineIndex,
        1,
      );
      expect(controller.editedLines[0].text, 'Line 1');
      expect(controller.editedLines[1].text, 'Line 2');

      controller.dispose();
    });
  });

  group('Phase 6 Stage 3 — Persistence & Copyright Policy Tests', () {
    test('saves eligible personal lyrics through existing repository and handles 409 conflict safely', () async {
      final repo = _Stage3FakeLyricsRepository();
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );
      final controller = LyricsSyncEditorController(
        title: 'Midnight Pulse',
        userLyrics: _makePersonalSyncedLyrics(),
      );
      expect(controller.canPersist, isTrue);

      controller.selectLine(0);
      controller.adjustSelectedLine(250);
      final saved = await controller.saveChanges(provider);
      expect(saved, isNotNull);
      expect(repo.updateCalls, 1);
      expect(repo.lastUpdatedDraft?.syncedLines.first.startTimeMs, 5250);
      expect(controller.hasUnsavedChanges, isFalse);
      expect(controller.userLyrics?.version, 2);

      // Simulate HTTP 409 optimistic concurrency conflict
      controller.adjustSelectedLine(100);
      repo.nextUpdateError = const NetworkException(
        'Version conflict: reload latest version.',
        statusCode: 409,
      );
      final conflictRes = await controller.saveChanges(provider);
      expect(conflictRes, isNull);
      expect(controller.versionConflict, isTrue);
      expect(controller.hasUnsavedChanges, isTrue);

      // Reload latest from server clears conflict
      final reloaded = await controller.reloadLatestFromServer(provider);
      expect(reloaded, isTrue);
      expect(controller.versionConflict, isFalse);
      expect(controller.hasUnsavedChanges, isFalse);

      controller.dispose();
    });

    test('blocks persisting prohibited third-party provider lyrics (LRCLIB / Musixmatch / catalog)', () async {
      final repo = _Stage3FakeLyricsRepository();
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      final thirdPartyDoc = _makePersonalSyncedLyrics(source: 'lrclib');
      final controller = LyricsSyncEditorController(
        title: 'Provider Song',
        userLyrics: thirdPartyDoc,
      );
      expect(controller.canPersist, isFalse);
      expect(controller.persistenceRestrictionReason, isNotNull);

      controller.selectLine(0);
      controller.adjustSelectedLine(100);
      final result = await controller.saveChanges(provider);
      expect(result, isNull);
      expect(repo.updateCalls, 0);

      controller.dispose();
    });
  });

  group('Phase 6 Stage 3 — UI & Lifecycle Widget Tests', () {
    testWidgets(
      'displays selected line, updates preview on adjust/undo, warns on unsaved exit, and renders Urdu RTL cleanly',
      (tester) async {
        final repo = _Stage3FakeLyricsRepository();
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'valid-jwt',
        );
        final urduDoc = _makePersonalSyncedLyrics(
          languageCode: 'ur',
          script: 'Urdu',
          direction: 'rtl',
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => LyricsSyncEditorScreen(
                              userLyrics: urduDoc,
                              playbackPositionOverride: const Duration(
                                milliseconds: 10200,
                              ),
                            ),
                          ),
                        );
                      },
                      child: const Text('Open Editor'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Editor'));
        await tester.pumpAndSettle();

        // Line 1 (10000ms) is ACTIVE at 10200ms playback position
        expect(
          find.byKey(const Key('sync_editor_active_badge_1')),
          findsOneWidget,
        );

        // Select line 1 and shift forward +100ms -> Unsaved badge appears
        await tester.tap(find.byKey(const Key('sync_editor_line_1')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('sync_editor_shift_forward_button')));
        await tester.pump();
        expect(find.byKey(const Key('sync_editor_unsaved_badge')), findsOneWidget);

        // Undo reverts adjustment & removes Unsaved badge
        await tester.tap(find.byKey(const Key('sync_editor_undo_button')));
        await tester.pump();
        expect(find.byKey(const Key('sync_editor_unsaved_badge')), findsNothing);

        // Make another adjustment, tap back -> Unsaved Changes confirmation dialog appears
        await tester.tap(find.byKey(const Key('sync_editor_shift_forward_button')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('sync_editor_back_button')));
        await tester.pumpAndSettle();

        expect(find.text('Discard Unsaved Timing Changes?'), findsOneWidget);

        // Tap Keep Editing stays on editor
        await tester.tap(find.byKey(const Key('sync_editor_keep_editing_button')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('sync_editor_unsaved_badge')), findsOneWidget);

        // Tap back again -> Discard exits and disposes screen cleanly
        await tester.tap(find.byKey(const Key('sync_editor_back_button')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('sync_editor_discard_button')));
        await tester.pumpAndSettle();
        expect(find.text('Open Editor'), findsOneWidget);
      },
    );
  });
}
