import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/models/user_lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/ai_lyrics_generator_screen.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/lyrics/screens/personal_lyrics_editor_screen.dart';
import 'package:cadence_ai/features/lyrics/screens/personal_lyrics_library_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeStage6LyricsRepository extends LyricsRepository {
  final List<UserLyricsModel> store = <UserLyricsModel>[];
  int createCalls = 0;
  int updateCalls = 0;
  int deleteCalls = 0;
  int listCalls = 0;
  String? lastSearchQuery;
  UserLyricsDraft? lastCreatedDraft;
  UserLyricsDraft? lastUpdatedDraft;
  Completer<UserLyricsModel>? createCompleter;
  Exception? nextError;
  LyricsGenerationResultModel? nextGenerationResult;

  @override
  Future<LyricsGenerationResultModel> generateOriginalLyrics({
    required LyricsGenerationRequestModel request,
    required String accessToken,
  }) async {
    return nextGenerationResult ??
        const LyricsGenerationResultModel(
          status: LyricsGenerationStatus.generated,
          title: 'Starlight Horizon',
          lyrics: '[Verse 1]\nWe chase the glowing horizon',
          genre: 'Pop',
          mood: 'Emotional',
          language: 'English',
          languageCode: 'en',
          nativeLanguageName: 'English',
          script: 'Latin',
          textDirection: 'ltr',
          structure: <String>['Verse 1'],
          wordCount: 6,
        );
  }

  @override
  Future<UserLyricsModel> createUserLyrics({
    required UserLyricsDraft draft,
    required String accessToken,
  }) async {
    createCalls++;
    lastCreatedDraft = draft;
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    if (createCompleter != null) {
      return createCompleter!.future;
    }
    final now = DateTime.utc(2026, 12, 22, 12, 0);
    final created = UserLyricsModel(
      id: 'uly_${store.length + 1}',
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
      isFavorite: draft.isFavorite,
      tags: draft.tags,
      syncedLines: draft.syncedLines,
      createdAt: now,
      updatedAt: now,
      version: 1,
    );
    store.insert(0, created);
    return created;
  }

  @override
  Future<UserLyricsPageModel> listUserLyrics({
    required String accessToken,
    int page = 1,
    int limit = 20,
    String? search,
    String sort = 'updated_desc',
    bool favoritesOnly = false,
  }) async {
    listCalls++;
    lastSearchQuery = search;
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    var filtered = List<UserLyricsModel>.from(store);
    if (favoritesOnly) {
      filtered = filtered.where((e) => e.isFavorite).toList();
    }
    if (search != null && search.trim().isNotEmpty) {
      final q = search.trim().toLowerCase();
      filtered = filtered
          .where(
            (e) =>
                e.title.toLowerCase().contains(q) ||
                e.artist.toLowerCase().contains(q),
          )
          .toList();
    }
    return UserLyricsPageModel(
      items: filtered,
      page: page,
      limit: limit,
      total: filtered.length,
      hasMore: false,
    );
  }

  @override
  Future<UserLyricsModel> updateUserLyrics({
    required String lyricsId,
    required UserLyricsDraft draft,
    required String accessToken,
  }) async {
    updateCalls++;
    lastUpdatedDraft = draft;
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    final idx = store.indexWhere((e) => e.id == lyricsId);
    final existing = store[idx];
    final updated = existing.copyWith(
      title: draft.title,
      artist: draft.artist,
      album: draft.album,
      lyricsText: draft.lyricsText,
      transliteratedLyricsText: draft.transliteratedLyricsText,
      isEdited: true,
      isFavorite: draft.isFavorite,
      tags: draft.tags,
      syncedLines: draft.syncedLines,
      updatedAt: DateTime.utc(2026, 12, 22, 13, 0),
      version: existing.version + 1,
    );
    store[idx] = updated;
    return updated;
  }

  @override
  Future<void> deleteUserLyrics({
    required String lyricsId,
    required String accessToken,
  }) async {
    deleteCalls++;
    store.removeWhere((e) => e.id == lyricsId);
  }

  @override
  Future<UserLyricsModel> updateUserLyricsFavorite({
    required String lyricsId,
    required bool isFavorite,
    required String accessToken,
  }) async {
    final idx = store.indexWhere((e) => e.id == lyricsId);
    final updated = store[idx].copyWith(isFavorite: isFavorite);
    store[idx] = updated;
    return updated;
  }
}

Widget _wrap(LyricsProvider provider, Widget child) {
  return ChangeNotifierProvider<LyricsProvider>.value(
    value: provider,
    child: MaterialApp(home: child),
  );
}

void main() {
  group('Stage 6: Lyrics Editor & Personal Library', () {
    testWidgets('editor creates and saves new lyrics with duplicate-save guard', (
      tester,
    ) async {
      final repo = _FakeStage6LyricsRepository();
      final completer = Completer<UserLyricsModel>();
      repo.createCompleter = completer;

      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      await tester.pumpWidget(
        _wrap(provider, const PersonalLyricsEditorScreen()),
      );

      await tester.enterText(
        find.byKey(const Key('personal_editor_title_input')),
        'Neon Horizon',
      );
      await tester.enterText(
        find.byKey(const Key('personal_editor_lyrics_input')),
        '[00:04.50]City lights glow\n[00:10.00]Under velvet skies',
      );

      final saveBtn = find.byKey(const Key('personal_editor_save_button'));
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pump();

      // Second tap while saving is ignored (duplicate save prevention)
      await tester.tap(saveBtn);
      await tester.pump();
      expect(repo.createCalls, 1);
      expect(
        find.byKey(const Key('personal_editor_saving_spinner')),
        findsOneWidget,
      );

      final now = DateTime.utc(2026, 12, 22);
      completer.complete(
        UserLyricsModel(
          id: 'uly_saved_1',
          userId: 'user_1',
          title: 'Neon Horizon',
          lyricsText: '[00:04.50]City lights glow\n[00:10.00]Under velvet skies',
          originalLyricsText:
              '[00:04.50]City lights glow\n[00:10.00]Under velvet skies',
          syncedLines: const <UserLyricsSyncedLineModel>[
            UserLyricsSyncedLineModel(
              lineIndex: 0,
              text: 'City lights glow',
              startTimeMs: 4500,
            ),
          ],
          createdAt: now,
          updatedAt: now,
          version: 1,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Update Lyrics'), findsOneWidget);
      expect(find.textContaining('LRC Synced (1)'), findsOneWidget);
    });

    testWidgets(
      'AI Lyrics Generator prefills editor on Edit & Save without auto-saving',
      (tester) async {
        final repo = _FakeStage6LyricsRepository();
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'valid-jwt',
        );

        const track = TrackModel(
          id: 'trk_stage6_1',
          title: 'Starlight Horizon',
          artistId: 'a1',
          artistName: 'Nova',
          audioUrl: 'https://cdn.example.com/starlight.mp3',
        );
        await tester.pumpWidget(
          _wrap(provider, const AiLyricsGeneratorScreen(track: track)),
        );
        await tester.pumpAndSettle();

        // Generating lyrics MUST NOT auto-save to MongoDB
        expect(repo.createCalls, 0);
        expect(find.text('Starlight Horizon'), findsWidgets);

        final editSaveBtn = find.byKey(const Key('lyrics_gen_edit_save_button'));
        await tester.ensureVisible(editSaveBtn);
        await tester.tap(editSaveBtn);
        await tester.pumpAndSettle();

        // Editor opened prefilled; still not saved until user taps Save
        expect(repo.createCalls, 0);
        expect(find.text('Starlight Horizon'), findsOneWidget);
        expect(find.text('AI Generated'), findsOneWidget);

        final saveBtn = find.byKey(const Key('personal_editor_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(repo.createCalls, 1);
        expect(repo.lastCreatedDraft?.lyricsSource, 'ai_generated');
      },
    );

    testWidgets(
      'Urdu & Roman Urdu editing preserves original Urdu RTL and separate Roman LTR',
      (tester) async {
        final repo = _FakeStage6LyricsRepository();
        final now = DateTime.utc(2026, 12, 22);
        const originalUrdu = 'چاندنی رات میں دل کی صدا';
        final existing = UserLyricsModel(
          id: 'uly_ur_1',
          userId: 'user_1',
          title: 'چاندنی رات',
          lyricsText: originalUrdu,
          originalLyricsText: originalUrdu,
          transliteratedLyricsText: 'chaandni raat mein dil ki sada',
          languageCode: 'ur',
          nativeLanguageName: 'اردو',
          script: 'Urdu',
          textDirection: 'rtl',
          romanization: 'cadence_standard',
          createdAt: now,
          updatedAt: now,
          version: 1,
        );
        repo.store.add(existing);

        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'valid-jwt',
        );

        await tester.pumpWidget(
          _wrap(provider, PersonalLyricsEditorScreen(existingLyrics: existing)),
        );

        // Primary Urdu editor is RTL
        final urduDir = tester.widget<Directionality>(
          find.byKey(const Key('personal_editor_lyrics_directionality')),
        );
        expect(urduDir.textDirection, TextDirection.rtl);

        // Switch to Roman Urdu tab -> LTR
        await tester.tap(find.byKey(const Key('personal_editor_tab_roman')));
        await tester.pumpAndSettle();

        final romanDir = tester.widget<Directionality>(
          find.byKey(const Key('personal_editor_roman_directionality')),
        );
        expect(romanDir.textDirection, TextDirection.ltr);

        await tester.enterText(
          find.byKey(const Key('personal_editor_roman_input')),
          'chaandni raat mein dil ki awaaz',
        );

        final saveBtn = find.byKey(const Key('personal_editor_save_button'));
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        expect(repo.updateCalls, 1);
        // Original Urdu preserved untouched!
        expect(repo.lastUpdatedDraft?.lyricsText, originalUrdu);
        expect(repo.lastUpdatedDraft?.originalLyricsText, originalUrdu);
        expect(
          repo.lastUpdatedDraft?.transliteratedLyricsText,
          'chaandni raat mein dil ki awaaz',
        );
      },
    );

    testWidgets('personal library supports search, favorite, delete confirm, and error retry', (
      tester,
    ) async {
      final repo = _FakeStage6LyricsRepository();
      final now = DateTime.utc(2026, 12, 22);
      repo.store.addAll(<UserLyricsModel>[
        UserLyricsModel(
          id: 'uly_1',
          userId: 'user_1',
          title: 'Sunset Melody',
          artist: 'Zainab',
          lyricsText: 'Golden skies',
          originalLyricsText: 'Golden skies',
          createdAt: now,
          updatedAt: now,
        ),
        UserLyricsModel(
          id: 'uly_2',
          userId: 'user_1',
          title: 'Rainy Lahore',
          artist: 'Bilal',
          lyricsText: 'بارش کی بوندیں',
          originalLyricsText: 'بارش کی بوندیں',
          languageCode: 'ur',
          nativeLanguageName: 'اردو',
          script: 'Urdu',
          textDirection: 'rtl',
          createdAt: now,
          updatedAt: now,
        ),
      ]);

      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );

      await tester.pumpWidget(
        _wrap(provider, const PersonalLyricsLibraryScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sunset Melody'), findsOneWidget);
      expect(find.text('Rainy Lahore'), findsOneWidget);

      // Favorite toggle
      await tester.tap(find.byKey(const Key('personal_library_fav_uly_1')));
      await tester.pumpAndSettle();
      expect(provider.savedLyrics.firstWhere((e) => e.id == 'uly_1').isFavorite, isTrue);

      // Search
      await tester.enterText(
        find.byKey(const Key('personal_library_search_input')),
        'Lahore',
      );
      await tester.tap(find.byKey(const Key('personal_library_search_submit')));
      await tester.pumpAndSettle();
      expect(repo.lastSearchQuery, 'Lahore');
      expect(find.text('Rainy Lahore'), findsOneWidget);
      expect(find.text('Sunset Melody'), findsNothing);

      // Delete confirmation dialog
      await tester.tap(find.byKey(const Key('personal_library_delete_uly_2')));
      await tester.pumpAndSettle();
      expect(find.text('Delete Saved Lyrics?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('personal_library_delete_confirm')));
      await tester.pumpAndSettle();
      expect(repo.deleteCalls, 1);
      expect(find.text('Rainy Lahore'), findsNothing);
    });

    testWidgets('handles authentication failure (401) and retry state cleanly', (
      tester,
    ) async {
      final repo = _FakeStage6LyricsRepository();
      repo.nextError = const UnauthorizedNetworkException(
        'Session expired. Please sign in again.',
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'expired-jwt',
      );

      await tester.pumpWidget(
        _wrap(provider, const PersonalLyricsLibraryScreen()),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('personal_library_error_state')),
        findsOneWidget,
      );
      expect(provider.isSessionExpired, isTrue);

      // Retry succeeds once error is cleared
      await tester.tap(find.byKey(const Key('personal_library_retry_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('personal_library_empty_state')),
        findsOneWidget,
      );
    });
  });
}
