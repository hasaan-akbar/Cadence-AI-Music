import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/features/lyrics/widgets/lyrics_line_widget.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Stage106FakeRepository extends LyricsRepository {
  _Stage106FakeRepository({
    required this.initialLyrics,
    required this.translatedLyrics,
  });

  final LyricsModel initialLyrics;
  final LyricsModel translatedLyrics;
  Map<String, dynamic>? lastPayload;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async => initialLyrics;

  @override
  Future<LyricsModel> translateLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    lastPayload = payload;
    return translatedLyrics;
  }
}

LyricsModel _timedOriginalLyrics() {
  return const LyricsModel(
    lyricsId: 'lyr-orig-106',
    trackId: 'trk-106',
    language: MusicLanguage.romanUrdu,
    sourceLanguage: 'ur',
    displayLanguage: 'roman_ur',
    isSynchronized: true,
    timingStatus: 'synced',
    timestampProvenance: 'original',
    isAiGenerated: true,
    lyricsSource: 'ai_generated',
    lyricsType: 'original',
    lines: <LyricsLineModel>[
      LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: '[Verse 1]'),
      LyricsLineModel(
        startTimeMs: 10000,
        endTimeMs: 14500,
        text: 'Raat ke saaye mein chaand chamke',
        timestampSource: 'original',
      ),
      LyricsLineModel(
        startTimeMs: 15000,
        endTimeMs: 19500,
        text: 'Dil mein teri yaad har pal dhadke',
        timestampSource: 'original',
      ),
    ],
  );
}

LyricsModel _estimatedPashtoTranslation() {
  return const LyricsModel(
    lyricsId: 'lyr-tr-ps-106',
    trackId: 'trk-106',
    language: MusicLanguage.pashto,
    sourceLanguage: 'ur',
    displayLanguage: 'ps',
    isSynchronized: true,
    timingStatus: 'estimated_from_original',
    timestampProvenance: 'estimated_from_original',
    isTranslation: true,
    translationOf: 'lyr-orig-106',
    lyricsSource: 'ai_translation',
    lyricsType: 'translation',
    lines: <LyricsLineModel>[
      LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: '[Verse 1]'),
      LyricsLineModel(
        startTimeMs: 10000,
        endTimeMs: 14500,
        text: 'د شپې په سیوري کې سپوږمۍ مسکا کوي',
        timestampSource: 'estimated_from_original',
      ),
      LyricsLineModel(
        startTimeMs: 15000,
        endTimeMs: 19500,
        text: 'د زړه په درزا کې ستا یادونه راځي',
        timestampSource: 'estimated_from_original',
      ),
    ],
  );
}

void main() {
  group('Stage 10.6 — Flutter Estimated Lyrics Synchronization Timestamps', () {
    test('LyricsModel.fromMap parses estimated timestamp provenance and line timings from sections', () {
      final model = LyricsModel.fromMap(<String, dynamic>{
        'lyricsId': 'lyr-tr-106',
        'trackId': 'trk-106',
        'source_language': 'ur',
        'display_language': 'ps',
        'is_translation': true,
        'is_synchronized': true,
        'timing_status': 'estimated_from_original',
        'timestamp_provenance': 'estimated_from_original',
        'sections': <Map<String, dynamic>>[
          <String, dynamic>{
            'section_type': 'verse',
            'title': 'Verse 1',
            'lines': <Map<String, dynamic>>[
              <String, dynamic>{
                'text': 'د شپې په سیوري کې سپوږمۍ مسکا کوي',
                'start_time_ms': 10000,
                'end_time_ms': 14500,
                'timestamp_source': 'estimated_from_original',
              },
            ],
          },
        ],
      });

      expect(model.isSynchronized, isTrue);
      expect(model.hasReliableTimestamps, isTrue);
      expect(model.hasEstimatedTimestamps, isTrue);
      expect(model.timingStatus, 'estimated_from_original');
      expect(model.lines[1].startTimeMs, 10000);
      expect(model.lines[1].endTimeMs, 14500);
      expect(model.lines[1].isEstimatedTimestamp, isTrue);
    });

    test('provider sends source timestamps, syncs translated lyrics at live position, and preserves playback', () async {
      final repo = _Stage106FakeRepository(
        initialLyrics: _timedOriginalLyrics(),
        translatedLyrics: _estimatedPashtoTranslation(),
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      addTearDown(provider.dispose);

      await provider.loadLyrics(
        'trk-106',
        initialPosition: const Duration(milliseconds: 16000),
      );
      provider.onPlaybackStatusChanged(PlaybackStatus.playing);
      expect(provider.activeLineIndex, 2);

      // Translate while playing at 16s
      final translated = await provider.translateCurrentLyrics('ps');
      expect(translated, isNotNull);

      // Verify source line timestamps were forwarded in sections payload
      final sentSections = repo.lastPayload?['sections'] as List<dynamic>;
      final sentLines = (sentSections.first as Map)['lines'] as List<dynamic>;
      expect((sentLines[0] as Map)['start_time_ms'], 10000);
      expect((sentLines[1] as Map)['start_time_ms'], 15000);

      // Translated lyrics immediately highlight active line 2 at 16s without interrupting playback
      expect(provider.isSynchronized, isTrue);
      expect(provider.lyrics?.hasEstimatedTimestamps, isTrue);
      expect(provider.activeLineIndex, 2);
      expect(provider.playbackStatus, PlaybackStatus.playing);

      // Seeking updates active line cleanly on translated lyrics
      provider.syncToPosition(const Duration(milliseconds: 11000), isSeek: true);
      expect(provider.activeLineIndex, 1);

      // Switching back to original keeps live position sync intact
      provider.switchBackToOriginalLyrics();
      expect(provider.lyrics?.lyricsId, 'lyr-orig-106');
      expect(provider.lyrics?.hasEstimatedTimestamps, isFalse);
      expect(provider.activeLineIndex, 1);
    });

    test('untimed translated lyrics degrade gracefully to static unsynchronized display', () async {
      const untimedTranslation = LyricsModel(
        lyricsId: 'lyr-tr-untimed',
        trackId: 'trk-106',
        language: MusicLanguage.english,
        sourceLanguage: 'ur',
        displayLanguage: 'en',
        isSynchronized: false,
        timingStatus: 'unavailable',
        timestampProvenance: 'unavailable',
        isTranslation: true,
        translationOf: 'lyr-orig-106',
        lines: <LyricsLineModel>[
          LyricsLineModel(
            startTimeMs: 0,
            endTimeMs: 0,
            text: 'Untimed translated line',
            timestampSource: 'unavailable',
          ),
        ],
      );
      final repo = _Stage106FakeRepository(
        initialLyrics: _timedOriginalLyrics(),
        translatedLyrics: untimedTranslation,
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      addTearDown(provider.dispose);

      await provider.loadLyrics('trk-106');
      await provider.translateCurrentLyrics('en');

      expect(provider.isSynchronized, isFalse);
      expect(provider.lyrics?.hasReliableTimestamps, isFalse);
      expect(provider.lyrics?.hasEstimatedTimestamps, isFalse);
    });

    testWidgets('SynchronizedLyricsScreen shows Estimated sync badge for translated RTL lyrics and restores original', (
      WidgetTester tester,
    ) async {
      final repo = _Stage106FakeRepository(
        initialLyrics: _timedOriginalLyrics(),
        translatedLyrics: _estimatedPashtoTranslation(),
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-token',
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: SynchronizedLyricsScreen(trackId: 'trk-106'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await provider.translateCurrentLyrics('ps');
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('lyrics_estimated_sync_badge')), findsOneWidget);
      expect(find.text('Estimated sync'), findsOneWidget);
      final lineWidget = tester.widget<LyricsLineWidget>(
        find.byKey(const Key('lyrics_line_1')),
      );
      expect(lineWidget.textDirection, TextDirection.rtl);

      // Tap Original chip to restore original Roman Urdu (LTR) without estimated badge
      await tester.tap(find.byKey(const Key('lyrics_switch_original_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('lyrics_estimated_sync_badge')), findsNothing);
      final restoredLine = tester.widget<LyricsLineWidget>(
        find.byKey(const Key('lyrics_line_1')),
      );
      expect(restoredLine.textDirection, TextDirection.ltr);
    });
  });
}
