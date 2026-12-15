import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_version_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/lyrics_details_screen.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubLyricsDetailsRepository extends LyricsRepository {
  _StubLyricsDetailsRepository({
    required this.canonical,
    List<LyricsVersionModel>? versions,
    this.failFetch = false,
  }) : personalVersions = List<LyricsVersionModel>.from(
         versions ?? const <LyricsVersionModel>[],
       );

  final LyricsModel? canonical;
  final List<LyricsVersionModel> personalVersions;
  bool failFetch;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    if (failFetch) {
      failFetch = false;
      throw const NetworkException('Lyrics server unreachable.');
    }
    if (accessToken != null &&
        accessToken.isNotEmpty &&
        personalVersions.isNotEmpty) {
      return personalVersions.first.lyrics;
    }
    return canonical;
  }

  @override
  Future<List<LyricsVersionModel>> listPersonalVersions({
    required String trackId,
    required String accessToken,
  }) async {
    return List<LyricsVersionModel>.unmodifiable(personalVersions);
  }

  @override
  Future<LyricsVersionModel> renamePersonalVersion({
    required String trackId,
    required String lyricsId,
    required String versionName,
    required String accessToken,
  }) async {
    final idx = personalVersions.indexWhere((v) => v.versionId == lyricsId);
    final updatedLyrics = personalVersions[idx].lyrics == null
        ? null
        : LyricsModel(
            lyricsId: personalVersions[idx].lyrics!.lyricsId,
            trackId: personalVersions[idx].lyrics!.trackId,
            versionName: versionName,
            language: personalVersions[idx].lyrics!.language,
            outputMode: personalVersions[idx].lyrics!.outputMode,
            isSynchronized: personalVersions[idx].lyrics!.isSynchronized,
            isAiGenerated: personalVersions[idx].lyrics!.isAiGenerated,
            sourceLabel: personalVersions[idx].lyrics!.sourceLabel,
            hasPersonalVersion: true,
            versionNumber: personalVersions[idx].versionNumber,
            lines: personalVersions[idx].lyrics!.lines,
            updatedAt: DateTime.utc(2026, 12, 12),
          );
    final updated = personalVersions[idx].copyWith(
      versionName: versionName,
      lyrics: updatedLyrics,
    );
    personalVersions[idx] = updated;
    return updated;
  }

  @override
  Future<void> deletePersonalVersion({
    required String trackId,
    required String lyricsId,
    required String accessToken,
  }) async {
    personalVersions.removeWhere((v) => v.versionId == lyricsId);
  }
}

final LyricsModel _canonicalLyrics = LyricsModel(
  lyricsId: 'lyr_canon',
  trackId: 'trk_1',
  versionName: 'Original Lyrics',
  language: MusicLanguage.urdu,
  outputMode: LyricsOutputMode.source,
  isSynchronized: true,
  isAiGenerated: true,
  sourceLabel: 'Cadence AI Lyrics',
  translationLanguage: 'en',
  narrativeSummary: 'Generated lyric transcription with Roman transliteration.',
  lines: const <LyricsLineModel>[
    LyricsLineModel(
      startTimeMs: 0,
      endTimeMs: 12000,
      text: 'Original canonical first line',
      romanText: 'Raat ke saaye mein',
      translation: 'In the shadows of the night',
      confidence: 0.92,
    ),
    LyricsLineModel(
      startTimeMs: 12000,
      endTimeMs: 24000,
      text: 'Original canonical second line',
      romanText: 'Sitaray bol uthay',
      translation: 'The stars began to speak',
      confidence: 0.58,
    ),
  ],
  updatedAt: DateTime.utc(2026, 12, 10),
);

final LyricsModel _personalLyrics = LyricsModel(
  lyricsId: 'lyr_user_1',
  trackId: 'trk_1',
  versionName: 'Concert Roman Edit',
  language: MusicLanguage.urdu,
  outputMode: LyricsOutputMode.roman,
  isSynchronized: true,
  isAiGenerated: true,
  sourceLabel: 'Personal Edit',
  translationLanguage: 'en',
  hasPersonalVersion: true,
  versionNumber: 1,
  lines: const <LyricsLineModel>[
    LyricsLineModel(
      startTimeMs: 0,
      endTimeMs: 12000,
      text: 'Personal edited first line',
      romanText: 'Raat ke saaye mein (edited)',
      translation: 'In the shadows of the night',
      confidence: 0.96,
    ),
    LyricsLineModel(
      startTimeMs: 12000,
      endTimeMs: 24000,
      text: 'Personal edited second line',
      romanText: 'Sitaray bol uthay (edited)',
      translation: 'The stars began to speak',
      confidence: 0.62,
    ),
  ],
  updatedAt: DateTime.utc(2026, 12, 11),
);

void main() {
  testWidgets(
    'LyricsDetailsScreen renders metadata, AI provenance, low-confidence flag, script/translation options, and supports renaming, viewing original, deleting versions, and copying excerpt',
    (tester) async {
      final repo = _StubLyricsDetailsRepository(
        canonical: _canonicalLyrics,
        versions: <LyricsVersionModel>[
          LyricsVersionModel(
            versionId: 'lyr_user_1',
            authorId: 'usr_a',
            updatedAt: DateTime.utc(2026, 12, 11),
            trackId: 'trk_1',
            versionName: 'Concert Roman Edit',
            versionNumber: 1,
            lyrics: _personalLyrics,
          ),
        ],
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'jwt_token',
      );
      final navigated = <String?>[];

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: provider,
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const LyricsDetailsScreen(trackId: 'trk_1'),
            onGenerateRoute: (settings) {
              navigated.add(settings.name);
              return MaterialPageRoute<void>(
                settings: settings,
                builder: (_) => Scaffold(body: Text('Dest: ${settings.name}')),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Provenance, AI-generated badge, low-confidence warning, Roman default.
      expect(find.byKey(const Key('lyrics_details_ai_badge')), findsOneWidget);
      expect(
        find.byKey(const Key('lyrics_details_low_confidence_banner')),
        findsOneWidget,
      );
      expect(find.text('Raat ke saaye mein (edited)'), findsOneWidget);
      expect(find.text('Uncertain • 62%'), findsOneWidget);

      // Toggle dual translation -> shows English translation line.
      await tester.ensureVisible(
        find.byKey(const Key('lyrics_details_translate_toggle')),
      );
      await tester.tap(
        find.byKey(const Key('lyrics_details_translate_toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('In the shadows of the night'), findsOneWidget);

      // Switch to View Original -> displays preserved canonical lyrics.
      await tester.ensureVisible(
        find.byKey(const Key('lyrics_details_view_original_button')),
      );
      await tester.tap(
        find.byKey(const Key('lyrics_details_view_original_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Raat ke saaye mein'), findsOneWidget);

      // Reopen saved personal version by tapping its row.
      await tester.ensureVisible(
        find.byKey(const Key('lyrics_version_item_lyr_user_1')),
      );
      await tester.tap(find.byKey(const Key('lyrics_version_item_lyr_user_1')));
      await tester.pumpAndSettle();
      expect(find.text('Raat ke saaye mein (edited)'), findsOneWidget);

      // Rename personal version via dialog -> PATCH persists new name.
      await tester.tap(
        find.byKey(const Key('lyrics_version_rename_lyr_user_1')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('lyrics_version_rename_field')),
        'Late Night Unplugged',
      );
      await tester.tap(
        find.byKey(const Key('lyrics_version_rename_confirm_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Late Night Unplugged'), findsWidgets);

      // Copy lyric excerpt triggers non-blocking confirmation snackbar.
      await tester.ensureVisible(
        find.byKey(const Key('lyrics_details_copy_excerpt_button')),
      );
      await tester.tap(
        find.byKey(const Key('lyrics_details_copy_excerpt_button')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Copied lyric excerpt to clipboard.'), findsOneWidget);

      // Delete personal version with confirmation -> falls back to canonical lyrics.
      await tester.ensureVisible(
        find.byKey(const Key('lyrics_version_delete_lyr_user_1')),
      );
      await tester.tap(
        find.byKey(const Key('lyrics_version_delete_lyr_user_1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('lyrics_version_confirm_delete_button')),
      );
      await tester.pumpAndSettle();
      expect(provider.personalVersions, isEmpty);
      expect(provider.lyrics?.lyricsId, 'lyr_canon');

      // Quick navigation to Synchronized Lyrics view.
      await tester.tap(
        find.byKey(const Key('lyrics_details_open_synced_button')),
      );
      await tester.pumpAndSettle();
      expect(navigated.last, RouteNames.synchronizedLyrics);
    },
  );

  testWidgets(
    'LyricsDetailsScreen handles missing lyrics and error retry states cleanly',
    (tester) async {
      final repo = _StubLyricsDetailsRepository(
        canonical: null,
        failFetch: true,
      );
      final provider = LyricsProvider(repository: repo);

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: LyricsDetailsScreen(trackId: 'trk_empty'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Could Not Load Lyrics Details'), findsOneWidget);
      await tester.tap(find.byKey(const Key('lyrics_details_retry_button')));
      await tester.pumpAndSettle();
      expect(find.text('No Lyrics Available'), findsOneWidget);
    },
  );
}
