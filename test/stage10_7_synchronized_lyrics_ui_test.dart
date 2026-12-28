import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/features/lyrics/widgets/lyrics_line_widget.dart';
import 'package:cadence_ai/features/lyrics/widgets/lyrics_sync_indicator.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Stage107FakeRepository extends LyricsRepository {
  _Stage107FakeRepository({
    this.lyrics,
    this.loadDelay = Duration.zero,
    this.loadError,
  });

  LyricsModel? lyrics;
  Duration loadDelay;
  Object? loadError;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    if (loadDelay > Duration.zero) {
      await Future<void>.delayed(loadDelay);
    }
    if (loadError != null) throw loadError!;
    return lyrics;
  }

  @override
  Future<LyricsModel> translateLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    return lyrics!;
  }
}

LyricsModel _syncedAiLyrics() {
  return const LyricsModel(
    lyricsId: 'lyr-107',
    trackId: 'trk-107',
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
        startTimeMs: 5000,
        endTimeMs: 10000,
        text: 'Raat ke saaye mein chaand chamke',
        timestampSource: 'original',
      ),
      LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: '[Chorus]'),
      LyricsLineModel(
        startTimeMs: 11000,
        endTimeMs: 16000,
        text: 'Chalo saath mere is raat mein',
        timestampSource: 'original',
      ),
    ],
  );
}

LyricsModel _untimedFallbackLyrics() {
  return const LyricsModel(
    lyricsId: 'lyr-untimed-107',
    trackId: 'trk-untimed',
    language: MusicLanguage.english,
    sourceLanguage: 'en',
    displayLanguage: 'en',
    isSynchronized: false,
    timingStatus: 'unavailable',
    timestampProvenance: 'unavailable',
    isAiGenerated: true,
    lyricsSource: 'ai_generated',
    lyricsType: 'original',
    lines: <LyricsLineModel>[
      LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: '[Verse 1]'),
      LyricsLineModel(
        startTimeMs: 0,
        endTimeMs: 0,
        text: 'Plain readable lyric line without timestamps',
      ),
    ],
  );
}

void main() {
  group('Stage 10.7 — Unified Synchronized Lyrics UI/UX', () {
    testWidgets('renders styled section headers, active-line highlight, and language header', (
      WidgetTester tester,
    ) async {
      final repo = _Stage107FakeRepository(lyrics: _syncedAiLyrics());
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'token',
      );
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: SynchronizedLyricsScreen(trackId: 'trk-107'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Header displays language
      expect(find.byKey(const Key('lyrics_header_language')), findsOneWidget);
      expect(find.text('Roman Urdu'), findsWidgets);

      // Section headers render cleanly in uppercase without brackets
      expect(find.text('VERSE 1'), findsOneWidget);
      expect(find.text('CHORUS'), findsOneWidget);

      // Sync to 6s -> line 1 active
      provider.onPlaybackStatusChanged(PlaybackStatus.playing);
      provider.syncToPosition(const Duration(seconds: 6), isSeek: true);
      await tester.pumpAndSettle();

      final activeWidget = tester.widget<LyricsLineWidget>(
        find.byKey(const Key('lyrics_line_1')),
      );
      expect(activeWidget.isActive, isTrue);
      expect(find.textContaining('NOW SINGING'), findsOneWidget);

      // No obsolete "Static Lyrics" option anywhere in UI
      expect(find.text('Static Lyrics'), findsNothing);
    });

    testWidgets('displays untimed lyrics cleanly without obsolete Static Lyrics option', (
      WidgetTester tester,
    ) async {
      final repo = _Stage107FakeRepository(lyrics: _untimedFallbackLyrics());
      final provider = LyricsProvider(repository: repo);
      addTearDown(provider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: SynchronizedLyricsScreen(trackId: 'trk-untimed'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Plain readable lyric line without timestamps'),
        findsOneWidget,
      );
      expect(find.text('VERSE 1'), findsOneWidget);
      expect(find.text('Static Lyrics'), findsNothing);

      // Switch to Track & Notes tab -> LyricsSyncIndicator shows honest Timing unavailable
      await tester.tap(find.byKey(const Key('lyrics_tab_context')));
      await tester.pumpAndSettle();
      expect(find.text('Timing unavailable'), findsOneWidget);
      expect(find.text('Static Lyrics'), findsNothing);
    });

    testWidgets('LyricsSyncIndicator distinguishes Synced, Estimated sync, and Timing unavailable', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: <Widget>[
                LyricsSyncIndicator(isSynced: true, isEstimated: false),
                LyricsSyncIndicator(isSynced: true, isEstimated: true),
                LyricsSyncIndicator(isSynced: false, isEstimated: false),
              ],
            ),
          ),
        ),
      );

      expect(find.text('Synced'), findsOneWidget);
      expect(find.text('Estimated sync'), findsOneWidget);
      expect(find.text('Timing unavailable'), findsOneWidget);
      expect(find.text('Static Lyrics'), findsNothing);
    });

    testWidgets('renders loading, empty, and network error states cleanly', (
      WidgetTester tester,
    ) async {
      // 1. Loading state
      final loadingRepo = _Stage107FakeRepository(
        lyrics: _syncedAiLyrics(),
        loadDelay: const Duration(milliseconds: 200),
      );
      final loadingProvider = LyricsProvider(repository: loadingRepo);
      addTearDown(loadingProvider.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: loadingProvider,
          child: const MaterialApp(
            home: SynchronizedLyricsScreen(trackId: 'trk-107'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(
        find.byKey(const Key('lyrics_loading_indicator')),
        findsOneWidget,
      );
      await tester.pumpAndSettle();

      // 2. Empty state
      final emptyRepo = _Stage107FakeRepository(lyrics: null);
      final emptyProvider = LyricsProvider(repository: emptyRepo);
      addTearDown(emptyProvider.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: emptyProvider,
          child: const MaterialApp(
            home: SynchronizedLyricsScreen(trackId: 'trk-empty'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No Lyrics Available'), findsOneWidget);

      // 3. Network error state
      final errorRepo = _Stage107FakeRepository(
        loadError: const NetworkException('Unable to reach server.', statusCode: 503),
      );
      final errorProvider = LyricsProvider(repository: errorRepo);
      addTearDown(errorProvider.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: errorProvider,
          child: const MaterialApp(
            home: SynchronizedLyricsScreen(trackId: 'trk-err'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Could Not Load Lyrics'), findsOneWidget);
      expect(find.byKey(const Key('lyrics_retry_button')), findsOneWidget);
    });

    testWidgets('renders responsively on narrow phone and wide tablet viewports without overflow', (
      WidgetTester tester,
    ) async {
      final repo = _Stage107FakeRepository(lyrics: _syncedAiLyrics());
      final provider = LyricsProvider(repository: repo);
      addTearDown(provider.dispose);

      for (final size in <Size>[const Size(360, 640), const Size(1024, 800)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk-107'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Raat ke saaye mein chaand chamke'), findsOneWidget);
      }
    });
  });
}
