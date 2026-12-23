import 'dart:async';
import 'dart:io';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/user_lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/lyrics_sync_editor_screen.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_sync_draft_service.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_sync_editor_controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Stage4FakeLyricsRepository extends LyricsRepository {
  int updateCalls = 0;
  UserLyricsDraft? lastUpdatedDraft;
  Completer<UserLyricsModel>? updateCompleter;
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
    if (updateCompleter != null) {
      return updateCompleter!.future;
    }
    final now = DateTime.utc(2026, 12, 22, 17, 0);
    final updated = UserLyricsModel(
      id: lyricsId,
      userId: 'user_a',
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

class _CountingDraftService extends LyricsSyncDraftService {
  _CountingDraftService({required super.storageDirectoryPath});

  int saveCalls = 0;
  int deleteCalls = 0;

  @override
  Future<bool> saveDraft(LyricsSyncDraft draft) {
    saveCalls++;
    return super.saveDraft(draft);
  }

  @override
  Future<void> deleteDraft(String draftKey) {
    deleteCalls++;
    return super.deleteDraft(draftKey);
  }
}

class _InMemoryDraftService extends LyricsSyncDraftService {
  final Map<String, LyricsSyncDraft> _store = <String, LyricsSyncDraft>{};

  @override
  Future<bool> saveDraft(LyricsSyncDraft draft) async {
    _store[draft.draftKey] = draft;
    return true;
  }

  @override
  Future<LyricsSyncDraft?> loadDraft(String draftKey) async => _store[draftKey];

  @override
  Future<void> deleteDraft(String draftKey) async {
    _store.remove(draftKey);
  }
}

UserLyricsModel _makeUrduPersonalLyrics({
  String id = 'uly_stage4_1',
  String userId = 'user_a',
  String source = 'user_created',
  int version = 1,
}) {
  final now = DateTime.utc(2026, 12, 22, 16, 0);
  return UserLyricsModel(
    id: id,
    userId: userId,
    title: 'چاندنی رات',
    artist: 'Cadence Artist',
    lyricsText: '[00:04.00]دل کی بات سنو\n[00:09.00]رات کی خاموشی میں',
    originalLyricsText:
        '[00:04.00]دل کی بات سنو\n[00:09.00]رات کی خاموشی میں',
    transliteratedLyricsText: 'dil ki baat suno\nraat ki khamoshi mein',
    languageCode: 'ur',
    nativeLanguageName: 'اردو',
    script: 'Urdu',
    textDirection: 'rtl',
    romanization: 'cadence_standard',
    lyricsSource: source,
    syncedLines: const <UserLyricsSyncedLineModel>[
      UserLyricsSyncedLineModel(
        lineIndex: 0,
        text: 'دل کی بات سنو',
        startTimeMs: 4000,
        endTimeMs: 8500,
        transliteratedText: 'dil ki baat suno',
      ),
      UserLyricsSyncedLineModel(
        lineIndex: 1,
        text: 'رات کی خاموشی میں',
        startTimeMs: 9000,
        endTimeMs: 13500,
        transliteratedText: 'raat ki khamoshi mein',
      ),
    ],
    createdAt: now,
    updatedAt: now,
    version: version,
  );
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('cadence_stage4_drafts_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('Phase 6 Stage 4 — Draft Persistence, Debounce & Restart Recovery', () {
    test(
      'debounces rapid edits, persists draft atomically, and recovers across simulated app restart with Urdu/Roman Urdu & start/end integrity',
      () async {
        final draftService = _CountingDraftService(
          storageDirectoryPath: tempDir.path,
        );
        final doc = _makeUrduPersonalLyrics();

        // Session 1: Rapid edits coalesce into a single debounced write
        final session1 = LyricsSyncEditorController(
          title: doc.title,
          sourceTrackId: 'trk_ur_1',
          userLyrics: doc,
          draftService: draftService,
          autosaveDebounce: const Duration(milliseconds: 60),
        );

        session1.selectLine(0);
        session1.adjustSelectedLine(100);
        session1.adjustSelectedLine(100);
        session1.adjustSelectedLine(100); // Total +300ms -> 4300ms..8800ms
        expect(session1.draftStatus, LyricsSyncDraftStatus.unsavedChanges);
        expect(draftService.saveCalls, 0);

        // Wait for debounce to fire
        await Future<void>.delayed(const Duration(milliseconds: 120));
        expect(draftService.saveCalls, 1);
        expect(session1.draftStatus, LyricsSyncDraftStatus.draftSaved);
        session1.dispose();

        // Session 2 (simulated app restart with brand-new service & controller)
        final restartedService = LyricsSyncDraftService(
          storageDirectoryPath: tempDir.path,
        );
        final session2 = LyricsSyncEditorController(
          title: doc.title,
          sourceTrackId: 'trk_ur_1',
          userLyrics: doc,
          draftService: restartedService,
        );

        final found = await session2.checkForRecoverableDraft();
        expect(found, isTrue);
        expect(session2.draftStatus, LyricsSyncDraftStatus.recoveryAvailable);

        // Existing saved lines are NOT silently overwritten before user restores
        expect(session2.editedLines[0].startTimeMs, 4000);

        // User chooses Restore Draft
        session2.restoreRecoveredDraft();
        expect(session2.editedLines[0].startTimeMs, 4300);
        expect(session2.editedLines[0].endTimeMs, 8800); // endTimeMs preserved!
        expect(session2.editedLines[0].romanText, 'dil ki baat suno');
        expect(session2.editedLines[0].text, 'دل کی بات سنو');
        expect(
          session2
              .evaluatePreview(const Duration(milliseconds: 4400))
              .activeLineIndex,
          0,
        );
        session2.dispose();
      },
    );

    test(
      'handles corrupted drafts, invalid timestamps, and enforces ownership/track isolation',
      () async {
        final service = LyricsSyncDraftService(
          storageDirectoryPath: tempDir.path,
        );
        final docA = _makeUrduPersonalLyrics(id: 'uly_doc_a', userId: 'user_a');
        final keyA = LyricsSyncDraftService.buildDraftKey(lyricsId: docA.id);

        // Corrupted JSON file returns null safely without throwing
        final corruptFile = File(
          '${tempDir.path}${Platform.pathSeparator}$keyA.json',
        );
        await corruptFile.writeAsString('{corrupted json!!!');
        expect(await service.loadDraft(keyA), isNull);

        // Invalid start/end timestamp (endTimeMs <= startTimeMs) rejected on parse
        final badDraft = LyricsSyncDraft.fromMap(<String, dynamic>{
          'schemaVersion': 1,
          'draftKey': keyA,
          'lyricsId': docA.id,
          'lyricsSource': 'user_created',
          'originalVersion': 1,
          'modifiedAt': DateTime.now().toUtc().toIso8601String(),
          'lines': <Map<String, dynamic>>[
            <String, dynamic>{
              'lineIndex': 0,
              'originalStartTimeMs': 4000,
              'modifiedStartTimeMs': 5000,
              'modifiedEndTimeMs': 4500, // Invalid: end <= start
            },
          ],
        });
        expect(badDraft, isNull);

        // Valid draft for user_a / trk_a cannot be recovered for user_b or trk_b
        final validDraft = LyricsSyncDraft(
          draftKey: keyA,
          trackId: 'trk_a',
          lyricsId: docA.id,
          userId: 'user_a',
          lyricsSource: 'user_created',
          originalVersion: 1,
          lines: const <LyricsSyncDraftLine>[
            LyricsSyncDraftLine(
              lineIndex: 0,
              originalStartTimeMs: 4000,
              modifiedStartTimeMs: 4500,
            ),
            LyricsSyncDraftLine(
              lineIndex: 1,
              originalStartTimeMs: 9000,
              modifiedStartTimeMs: 9000,
            ),
          ],
          modifiedAt: DateTime.now().toUtc(),
        );
        await service.saveDraft(validDraft);

        // Wrong user -> rejected
        expect(
          await service.recoverDraft(
            draftKey: keyA,
            expectedLyricsId: docA.id,
            expectedUserId: 'user_b',
            expectedTrackId: 'trk_a',
            expectedLineCount: 2,
          ),
          isNull,
        );

        // Wrong track -> rejected
        expect(
          await service.recoverDraft(
            draftKey: keyA,
            expectedLyricsId: docA.id,
            expectedUserId: 'user_a',
            expectedTrackId: 'trk_b',
            expectedLineCount: 2,
          ),
          isNull,
        );

        // Matching user & track -> accepted
        expect(
          await service.recoverDraft(
            draftKey: keyA,
            expectedLyricsId: docA.id,
            expectedUserId: 'user_a',
            expectedTrackId: 'trk_a',
            expectedLineCount: 2,
          ),
          isNotNull,
        );
      },
    );
  });

  group('Phase 6 Stage 4 — Backend Save, Failure Preservation, 409 Conflict & Duplicate Guard', () {
    test(
      'deletes draft after successful save (no stale recovery), preserves draft on backend failure, handles 409 conflict, blocks duplicates & third-party',
      () async {
        final draftService = _CountingDraftService(
          storageDirectoryPath: tempDir.path,
        );
        final repo = _Stage4FakeLyricsRepository();
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'valid-jwt',
        );
        final doc = _makeUrduPersonalLyrics();

        final controller = LyricsSyncEditorController(
          title: doc.title,
          sourceTrackId: 'trk_ur_1',
          userLyrics: doc,
          draftService: draftService,
        );

        controller.selectLine(0);
        controller.adjustSelectedLine(250);

        // 1. Backend failure preserves local draft
        repo.nextUpdateError = const NetworkException(
          'Backend temporarily unreachable.',
          statusCode: 503,
        );
        final failedSave = await controller.saveChanges(provider);
        expect(failedSave, isNull);
        expect(controller.draftStatus, LyricsSyncDraftStatus.saveFailed);
        expect(await draftService.loadDraft(controller.draftKey), isNotNull);

        // 2. Duplicate save guard while in flight
        final completer = Completer<UserLyricsModel>();
        repo.updateCompleter = completer;
        final save1 = controller.saveChanges(provider);
        final save2 = controller.saveChanges(provider);
        expect(await save2, isNull);
        expect(repo.updateCalls, 2); // 1 failed + 1 in-flight (not 3!)

        completer.complete(
          doc.copyWith(
            version: 2,
            syncedLines: const <UserLyricsSyncedLineModel>[
              UserLyricsSyncedLineModel(
                lineIndex: 0,
                text: 'دل کی بات سنو',
                startTimeMs: 4250,
                endTimeMs: 8750,
                transliteratedText: 'dil ki baat suno',
              ),
              UserLyricsSyncedLineModel(
                lineIndex: 1,
                text: 'رات کی خاموشی میں',
                startTimeMs: 9000,
                endTimeMs: 13500,
                transliteratedText: 'raat ki khamoshi mein',
              ),
            ],
          ),
        );
        final saved = await save1;
        repo.updateCompleter = null;
        expect(saved, isNotNull);

        // 3. Local draft deleted on confirmed success -> no stale recovery prompt
        expect(await draftService.loadDraft(controller.draftKey), isNull);
        expect(await controller.checkForRecoverableDraft(), isFalse);

        // 4. HTTP 409 conflict preserves draft and explains reload
        controller.adjustSelectedLine(150);
        repo.nextUpdateError = const NetworkException(
          'Version conflict.',
          statusCode: 409,
        );
        final conflictSave = await controller.saveChanges(provider);
        expect(conflictSave, isNull);
        expect(controller.versionConflict, isTrue);
        expect(await draftService.loadDraft(controller.draftKey), isNotNull);

        // 5. Third-party lyrics remain strictly non-persistable
        final thirdPartyController = LyricsSyncEditorController(
          title: 'Provider Track',
          userLyrics: _makeUrduPersonalLyrics(
            id: 'uly_tp_1',
            source: 'lrclib',
          ),
          draftService: draftService,
        );
        thirdPartyController.selectLine(0);
        thirdPartyController.adjustSelectedLine(100);
        expect(await thirdPartyController.saveChanges(provider), isNull);

        controller.dispose();
        thirdPartyController.dispose();
      },
    );
  });

  group('Phase 6 Stage 4 — Recovery UI Dialog Widget Test', () {
    testWidgets(
      'prompts recovery confirmation dialog on reopen and restores draft on Restore tap',
      (tester) async {
        final draftService = _InMemoryDraftService();
        final doc = _makeUrduPersonalLyrics();
        final key = LyricsSyncDraftService.buildDraftKey(lyricsId: doc.id);

        // Pre-seed a recoverable draft from a crashed session
        await draftService.saveDraft(
          LyricsSyncDraft(
            draftKey: key,
            trackId: 'trk_ur_1',
            lyricsId: doc.id,
            userId: doc.userId,
            lyricsSource: doc.lyricsSource,
            originalVersion: doc.version,
            languageCode: 'ur',
            script: 'Urdu',
            textDirection: 'rtl',
            romanization: 'cadence_standard',
            lines: const <LyricsSyncDraftLine>[
              LyricsSyncDraftLine(
                lineIndex: 0,
                originalStartTimeMs: 4000,
                originalEndTimeMs: 8500,
                modifiedStartTimeMs: 4600,
                modifiedEndTimeMs: 9100,
                text: 'دل کی بات سنو',
                transliteratedText: 'dil ki baat suno',
              ),
              LyricsSyncDraftLine(
                lineIndex: 1,
                originalStartTimeMs: 9000,
                originalEndTimeMs: 13500,
                modifiedStartTimeMs: 9000,
                modifiedEndTimeMs: 13500,
                text: 'رات کی خاموشی میں',
                transliteratedText: 'raat ki khamoshi mein',
              ),
            ],
            modifiedAt: DateTime.now().toUtc(),
          ),
        );

        final provider = LyricsProvider(
          repository: _Stage4FakeLyricsRepository(),
          readAccessToken: () async => 'valid-jwt',
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: MaterialApp(
              home: LyricsSyncEditorScreen(
                userLyrics: doc,
                sourceTrackId: 'trk_ur_1',
                draftService: draftService,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Recovery dialog appears without silently overwriting saved lyrics
        expect(find.text('Recover Unsaved Timing Draft?'), findsOneWidget);

        await tester.tap(
          find.byKey(const Key('sync_editor_recovery_restore_button')),
        );
        await tester.pumpAndSettle();

        // Restored timestamp (00:04.60) and Draft Saved status badge shown
        expect(find.text('00:04.60'), findsOneWidget);
        expect(find.text('Draft Saved'), findsOneWidget);
      },
    );
  });
}
