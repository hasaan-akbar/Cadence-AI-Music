import 'dart:async';
import 'dart:io';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_transliteration_models.dart';
import 'package:cadence_ai/features/lyrics/models/user_lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/lyrics_sync_editor_screen.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_sync_draft_service.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_sync_editor_controller.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_sync_service.dart';
import 'package:cadence_ai/features/lyrics/widgets/lyrics_line_widget.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Stage5EndToEndRepository extends LyricsRepository {
  final Map<String, LyricsModel> trackLyrics = <String, LyricsModel>{};
  final Map<String, UserLyricsModel> savedDocs = <String, UserLyricsModel>{};
  int updateCalls = 0;
  Exception? nextUpdateError;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async => trackLyrics[trackId];

  @override
  Future<LyricsTransliterationResultModel> transliterateText({
    required LyricsTransliterationRequestModel request,
    required String accessToken,
  }) async {
    final lines = request.text.split('\n');
    return LyricsTransliterationResultModel(
      originalText: request.text,
      transliteratedText: List<String>.generate(
        lines.length,
        (i) => 'roman line ${i + 1}',
      ).join('\n'),
      sourceScript: 'Urdu',
      targetScript: 'Roman Urdu',
      romanization: 'cadence_standard',
      status: TransliterationStatus.transliterated,
    );
  }

  @override
  Future<UserLyricsModel> updateUserLyrics({
    required String lyricsId,
    required UserLyricsDraft draft,
    required String accessToken,
  }) async {
    updateCalls++;
    if (nextUpdateError != null) {
      final err = nextUpdateError!;
      nextUpdateError = null;
      throw err;
    }
    final existing = savedDocs[lyricsId]!;
    final updated = existing.copyWith(
      lyricsText: draft.lyricsText,
      originalLyricsText: draft.originalLyricsText,
      transliteratedLyricsText: draft.transliteratedLyricsText,
      syncedLines: draft.syncedLines,
      isEdited: true,
      updatedAt: DateTime.utc(2026, 12, 22, 18, 0),
      version: existing.version + 1,
    );
    savedDocs[lyricsId] = updated;
    return updated;
  }

  @override
  Future<UserLyricsModel> getUserLyricsById({
    required String lyricsId,
    required String accessToken,
  }) async => savedDocs[lyricsId]!;
}

UserLyricsModel _buildMixedUrduDoc({String source = 'user_created'}) {
  final now = DateTime.utc(2026, 12, 22, 17, 0);
  return UserLyricsModel(
    id: 'uly_e2e_ur_1',
    userId: 'user_e2e',
    title: 'Midnight چاندنی',
    artist: 'Cadence Collective',
    lyricsText:
        '[00:03.00]دل کی بات سنو Tonight\n[00:08.00]رات کی خاموشی میں\n[00:13.00]Stars align again',
    originalLyricsText:
        '[00:03.00]دل کی بات سنو Tonight\n[00:08.00]رات کی خاموشی میں\n[00:13.00]Stars align again',
    transliteratedLyricsText:
        'dil ki baat suno Tonight\nraat ki khamoshi mein\nStars align again',
    languageCode: 'ur',
    nativeLanguageName: 'اردو',
    script: 'Urdu',
    textDirection: 'rtl',
    romanization: 'cadence_standard',
    lyricsSource: source,
    syncedLines: const <UserLyricsSyncedLineModel>[
      UserLyricsSyncedLineModel(
        lineIndex: 0,
        text: 'دل کی بات سنو Tonight',
        startTimeMs: 3000,
        endTimeMs: 7500,
        transliteratedText: 'dil ki baat suno Tonight',
      ),
      UserLyricsSyncedLineModel(
        lineIndex: 1,
        text: 'رات کی خاموشی میں',
        startTimeMs: 8000,
        endTimeMs: 12500,
        transliteratedText: 'raat ki khamoshi mein',
      ),
      UserLyricsSyncedLineModel(
        lineIndex: 2,
        text: 'Stars align again',
        startTimeMs: 13000,
        endTimeMs: 17500,
        transliteratedText: 'Stars align again',
      ),
    ],
    createdAt: now,
    updatedAt: now,
    version: 1,
  );
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cadence_stage5_e2e_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Phase 6 Stage 5 — End-to-End Synchronization, Editor & Recovery QA', () {
    test(
      'full playback lifecycle: stream updates, pause/resume, forward/backward seek, track switching isolation, and completion',
      () async {
        final repo = _Stage5EndToEndRepository();
        repo.trackLyrics['trk_1'] = LyricsModel(
          trackId: 'trk_1',
          language: MusicLanguage.urdu,
          isSynchronized: true,
          lines: const <LyricsLineModel>[
            LyricsLineModel(
              startTimeMs: 2000,
              endTimeMs: 6000,
              text: 'دل کی بات سنو',
            ),
            LyricsLineModel(
              startTimeMs: 6000,
              endTimeMs: 11000,
              text: 'رات کی خاموشی میں',
            ),
            LyricsLineModel(
              startTimeMs: 11000,
              endTimeMs: 16000,
              text: 'چاندنی بکھر گئی',
            ),
          ],
        );
        repo.trackLyrics['trk_2'] = LyricsModel(
          trackId: 'trk_2',
          language: MusicLanguage.english,
          isSynchronized: true,
          lines: const <LyricsLineModel>[
            LyricsLineModel(
              startTimeMs: 1000,
              endTimeMs: 5000,
              text: 'Second song line 1',
            ),
          ],
        );

        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'valid-jwt',
        );
        await provider.loadLyrics('trk_1');

        final posStream = StreamController<Duration>();
        final statusStream = StreamController<PlaybackStatus>();
        final doneStream = StreamController<void>();
        provider.bindPlaybackStreams(
          positionStream: posStream.stream,
          statusStream: statusStream.stream,
          completedStream: doneStream.stream,
        );

        // Playing updates active line
        statusStream.add(PlaybackStatus.playing);
        posStream.add(const Duration(milliseconds: 3000));
        await Future<void>.delayed(Duration.zero);
        expect(provider.activeLineIndex, 0);
        expect(provider.nextLineIndex, 1);

        // Pause freezes active line
        statusStream.add(PlaybackStatus.paused);
        await Future<void>.delayed(Duration.zero);
        posStream.add(const Duration(milliseconds: 9000));
        await Future<void>.delayed(Duration.zero);
        expect(provider.activeLineIndex, 0);

        // Forward seek updates immediately even while paused
        provider.syncToPosition(
          const Duration(milliseconds: 12000),
          isSeek: true,
        );
        expect(provider.activeLineIndex, 2);

        // Resume + backward seek
        statusStream.add(PlaybackStatus.playing);
        await Future<void>.delayed(Duration.zero);
        provider.syncToPosition(
          const Duration(milliseconds: 6500),
          isSeek: true,
        );
        expect(provider.activeLineIndex, 1);

        // Completion
        doneStream.add(null);
        await Future<void>.delayed(Duration.zero);
        expect(provider.syncStatus, LyricsSyncStatus.completed);
        expect(provider.activeLineIndex, 2);

        // Track switch isolates previous track state cleanly
        provider.onTrackChanged('trk_2');
        expect(provider.activeLineIndex, -1);
        await provider.loadLyrics(
          'trk_2',
          initialPosition: const Duration(milliseconds: 1500),
        );
        expect(provider.lyrics?.trackId, 'trk_2');
        expect(provider.activeLineIndex, 0);

        await posStream.close();
        await statusStream.close();
        await doneStream.close();
        provider.dispose();
      },
    );

    test(
      'full editor -> autosave -> restart recovery -> backend failure -> 409 conflict -> successful save & draft cleanup with Urdu/Roman Urdu survival',
      () async {
        final repo = _Stage5EndToEndRepository();
        final doc = _buildMixedUrduDoc();
        repo.savedDocs[doc.id] = doc;

        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'valid-jwt',
        );
        final draftService = LyricsSyncDraftService(
          storageDirectoryPath: tempDir.path,
        );

        // Session 1: Manual edit + Undo + Re-edit + Autosave
        final editor1 = LyricsSyncEditorController(
          title: doc.title,
          sourceTrackId: 'trk_mix',
          userLyrics: doc,
          draftService: draftService,
          autosaveDebounce: const Duration(milliseconds: 40),
        );
        editor1.selectLine(0);
        editor1.adjustSelectedLine(500); // 3000 -> 3500
        expect(
          editor1
              .evaluatePreview(const Duration(milliseconds: 3400))
              .activeLineIndex,
          -1, // Preview reflects modified 3500ms!
        );

        // Undo restores 3000ms and updates preview immediately
        editor1.undo();
        expect(
          editor1
              .evaluatePreview(const Duration(milliseconds: 3400))
              .activeLineIndex,
          0,
        );

        // Re-apply +400ms and let debounced autosave persist to disk
        editor1.adjustSelectedLine(400); // 3000 -> 3400, end 7500 -> 7900
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect(editor1.draftStatus, LyricsSyncDraftStatus.draftSaved);
        editor1.dispose();

        // Session 2: Restart recovery from disk
        final editor2 = LyricsSyncEditorController(
          title: doc.title,
          sourceTrackId: 'trk_mix',
          userLyrics: doc,
          draftService: LyricsSyncDraftService(
            storageDirectoryPath: tempDir.path,
          ),
        );
        expect(await editor2.checkForRecoverableDraft(), isTrue);
        editor2.restoreRecoveredDraft();
        expect(editor2.editedLines[0].startTimeMs, 3400);
        expect(editor2.editedLines[0].endTimeMs, 7900);
        expect(editor2.editedLines[0].romanText, 'dil ki baat suno Tonight');

        // Backend failure preserves local draft
        repo.nextUpdateError = const NetworkException(
          'Network offline',
          statusCode: 503,
        );
        expect(await editor2.saveChanges(provider), isNull);
        expect(await draftService.loadDraft(editor2.draftKey), isNotNull);

        // HTTP 409 prevents silent overwrite and preserves local draft
        repo.nextUpdateError = const NetworkException(
          'Conflict',
          statusCode: 409,
        );
        expect(await editor2.saveChanges(provider), isNull);
        expect(editor2.versionConflict, isTrue);
        expect(await draftService.loadDraft(editor2.draftKey), isNotNull);

        // Successful save cleans up local draft and preserves Urdu/Roman metadata
        final saved = await editor2.saveChanges(provider);
        expect(saved, isNotNull);
        expect(saved!.version, 2);
        expect(saved.languageCode, 'ur');
        expect(saved.script, 'Urdu');
        expect(saved.textDirection, 'rtl');
        expect(saved.romanization, 'cadence_standard');
        expect(saved.syncedLines.first.startTimeMs, 3400);
        expect(saved.syncedLines.first.endTimeMs, 7900);
        expect(
          saved.syncedLines.first.transliteratedText,
          'dil ki baat suno Tonight',
        );
        expect(await draftService.loadDraft(editor2.draftKey), isNull);

        // Third-party lyrics remain strictly non-persistable
        final thirdParty = LyricsSyncEditorController(
          title: 'External Song',
          userLyrics: _buildMixedUrduDoc(source: 'musixmatch'),
          draftService: draftService,
        );
        thirdParty.selectLine(0);
        thirdParty.adjustSelectedLine(100);
        expect(await thirdParty.saveChanges(provider), isNull);

        editor2.dispose();
        thirdParty.dispose();
        provider.dispose();
      },
    );

    testWidgets(
      'UI resilience: missing timestamps do not crash, long 120-line document scrolls smoothly, and editor disposal cleans up',
      (tester) async {
        final repo = _Stage5EndToEndRepository();
        // Missing timestamps track
        repo.trackLyrics['trk_static'] = const LyricsModel(
          trackId: 'trk_static',
          isSynchronized: false,
          lines: <LyricsLineModel>[
            LyricsLineModel(
              startTimeMs: 0,
              endTimeMs: 0,
              text: 'Static line without timestamps',
            ),
          ],
        );
        // Long 120-line synchronized track
        repo.trackLyrics['trk_120'] = LyricsModel(
          trackId: 'trk_120',
          isSynchronized: true,
          lines: List<LyricsLineModel>.generate(
            120,
            (i) => LyricsLineModel(
              startTimeMs: (i + 1) * 2000,
              endTimeMs: (i + 1) * 2000 + 1800,
              text: 'Long document lyric line ${i + 1}',
            ),
          ),
        );

        final provider = LyricsProvider(repository: repo);
        await provider.loadLyrics('trk_static');

        // 1. Missing timestamps render safely without crashing
        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_static'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Static line without timestamps'), findsOneWidget);

        // 2. Long 120-line document highlights & scrolls smoothly to line 100
        await provider.loadLyrics('trk_120');
        provider.onPlaybackStatusChanged(PlaybackStatus.playing);
        provider.syncToPosition(
          const Duration(milliseconds: 202500),
          isSeek: true,
        ); // line 100

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_120'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<LyricsLineWidget>(
                find.byKey(const Key('lyrics_line_100')),
              )
              .isActive,
          isTrue,
        );

        // 3. Open & dispose LyricsSyncEditorScreen cleanly with zero leaked timers
        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: MaterialApp(
              home: LyricsSyncEditorScreen(userLyrics: _buildMixedUrduDoc()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const Key('sync_editor_shift_forward_button')),
        );
        await tester.pump();

        // Dispose immediately while debounce timer is pending -> zero timer leak!
        await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
        await tester.pumpAndSettle();
      },
    );
  });
}
