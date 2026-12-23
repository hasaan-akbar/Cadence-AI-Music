import 'dart:async';

import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_transliteration_models.dart';
import 'package:cadence_ai/features/lyrics/models/user_lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_sync_service.dart';
import 'package:cadence_ai/features/lyrics/widgets/lyrics_line_widget.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeSyncLyricsRepository extends LyricsRepository {
  final Map<String, LyricsModel> lyricsByTrack = <String, LyricsModel>{};
  final Map<String, Completer<LyricsModel?>> pendingCompleters =
      <String, Completer<LyricsModel?>>{};

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) {
    final completer = pendingCompleters[trackId];
    if (completer != null) return completer.future;
    return Future<LyricsModel?>.value(lyricsByTrack[trackId]);
  }

  @override
  Future<LyricsTransliterationResultModel> transliterateText({
    required LyricsTransliterationRequestModel request,
    required String accessToken,
  }) async {
    return LyricsTransliterationResultModel(
      originalText: request.text,
      transliteratedText: 'dil ki baat suno\nraat ki khamoshi mein',
      sourceScript: 'Urdu',
      targetScript: 'Roman Urdu',
      romanization: 'cadence_standard',
      status: TransliterationStatus.transliterated,
    );
  }
}

void main() {
  const syncService = LyricsSynchronizationService();

  group('Phase 6 Stage 1 — Unit Tests: LyricsSynchronizationService', () {
    const sampleLines = <LyricsLineModel>[
      LyricsLineModel(startTimeMs: 5000, endTimeMs: 9000, text: 'Line 1'),
      LyricsLineModel(startTimeMs: 10000, endTimeMs: 14000, text: 'Line 2'),
      LyricsLineModel(startTimeMs: 15000, endTimeMs: 20000, text: 'Line 3'),
    ];

    test('handles position before first timestamp, exact boundary, between lines, and after last', () {
      final index = syncService.buildIndex(sampleLines);

      // Before first timestamp
      final before = syncService.evaluate(
        index: index,
        position: const Duration(milliseconds: 2500),
        isSynchronized: true,
      );
      expect(before.activeLineIndex, -1);
      expect(before.nextLineIndex, 0);
      expect(before.status, LyricsSyncStatus.waitingForFirstLine);

      // Exact boundary
      final exact = syncService.evaluate(
        index: index,
        position: const Duration(milliseconds: 5000),
        isSynchronized: true,
      );
      expect(exact.activeLineIndex, 0);
      expect(exact.nextLineIndex, 1);
      expect(exact.status, LyricsSyncStatus.syncing);

      // Between two lines (in gap between 9000ms and 10000ms)
      final between = syncService.evaluate(
        index: index,
        position: const Duration(milliseconds: 9500),
        isSynchronized: true,
      );
      expect(between.activeLineIndex, 0);
      expect(between.nextLineIndex, 1);

      // After last timestamp
      final afterLast = syncService.evaluate(
        index: index,
        position: const Duration(milliseconds: 30000),
        isSynchronized: true,
      );
      expect(afterLast.activeLineIndex, 2);
      expect(afterLast.nextLineIndex, -1);
    });

    test('handles duplicate timestamps deterministically without reordering source lines', () {
      const dupLines = <LyricsLineModel>[
        LyricsLineModel(startTimeMs: 5000, endTimeMs: 0, text: 'First at 5s'),
        LyricsLineModel(startTimeMs: 5000, endTimeMs: 0, text: 'Second at 5s'),
        LyricsLineModel(startTimeMs: 12000, endTimeMs: 0, text: 'Third at 12s'),
      ];
      final index = syncService.buildIndex(dupLines);

      final snap = syncService.evaluate(
        index: index,
        position: const Duration(milliseconds: 5000),
        isSynchronized: true,
      );
      expect(snap.activeLineIndex, 1);
      expect(snap.nextLineIndex, 2);
      // Source order untouched
      expect(dupLines[0].text, 'First at 5s');
      expect(dupLines[1].text, 'Second at 5s');
    });

    test('handles missing timestamps, invalid negative timestamps, empty, and single-line lyrics', () {
      // Empty
      expect(
        syncService.findActiveLineIndex(
          const <LyricsLineModel>[],
          const Duration(seconds: 5),
        ),
        -1,
      );

      // Missing timestamps (all 0ms)
      const untimed = <LyricsLineModel>[
        LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: 'Static 1'),
        LyricsLineModel(startTimeMs: 0, endTimeMs: 0, text: 'Static 2'),
      ];
      final untimedSnap = syncService.evaluate(
        index: syncService.buildIndex(untimed),
        position: const Duration(seconds: 5),
        isSynchronized: true,
      );
      expect(untimedSnap.activeLineIndex, -1);
      expect(untimedSnap.hasValidTimestamps, isFalse);
      expect(untimedSnap.status, LyricsSyncStatus.unsynchronized);

      // Invalid negative timestamp mixed with valid line
      const mixedInvalid = <LyricsLineModel>[
        LyricsLineModel(startTimeMs: -500, endTimeMs: 0, text: 'Invalid'),
        LyricsLineModel(startTimeMs: 4000, endTimeMs: 8000, text: 'Valid'),
      ];
      expect(
        syncService.findActiveLineIndex(
          mixedInvalid,
          const Duration(seconds: 5),
        ),
        1,
      );

      // Single-line timed lyrics
      const single = <LyricsLineModel>[
        LyricsLineModel(startTimeMs: 2000, endTimeMs: 6000, text: 'Only line'),
      ];
      final singleSnap = syncService.evaluate(
        index: syncService.buildIndex(single),
        position: const Duration(seconds: 3),
        isSynchronized: true,
      );
      expect(singleSnap.activeLineIndex, 0);
      expect(singleSnap.nextLineIndex, -1);
    });

    test('binary search handles large lyrics collections (1000 lines) with forward & backward seek', () {
      final largeLines = List<LyricsLineModel>.generate(
        1000,
        (i) => LyricsLineModel(
          startTimeMs: (i + 1) * 2000,
          endTimeMs: (i + 1) * 2000 + 1800,
          text: 'Line $i',
        ),
      );
      final index = syncService.buildIndex(largeLines);

      // Seek forward to line 750 (1502000ms)
      final forward = syncService.evaluate(
        index: index,
        position: const Duration(milliseconds: 1502500),
        isSynchronized: true,
      );
      expect(forward.activeLineIndex, 750);
      expect(forward.nextLineIndex, 751);

      // Seek backward to line 12 (26000ms)
      final backward = syncService.evaluate(
        index: index,
        position: const Duration(milliseconds: 26500),
        isSynchronized: true,
      );
      expect(backward.activeLineIndex, 12);
      expect(backward.nextLineIndex, 13);

      // Completed state
      final completed = syncService.evaluate(
        index: index,
        position: const Duration(milliseconds: 2500000),
        isSynchronized: true,
        isCompleted: true,
      );
      expect(completed.activeLineIndex, 999);
      expect(completed.nextLineIndex, -1);
      expect(completed.status, LyricsSyncStatus.completed);
    });

    test('parseLrc preserves metadata headers, multi-timestamps, [mm:ss.xxx], Unicode, and ignores bad tags', () {
      const rawLrc = '''
[ti:Chandni Raat]
[ar:Cadence Artist]
[offset:500]
[00:05.00][00:25.250]چاندنی رات میں دل کی صدا
[99:99.00]Invalid seconds tag safely ignored
[00:12.50]Chorus line
''';
      final parsed = syncService.parseLrc(rawLrc);
      expect(parsed.hasValidTimestamps, isTrue);
      expect(parsed.metadata['ti'], 'Chandni Raat');
      expect(parsed.metadata['ar'], 'Cadence Artist');
      expect(parsed.lines.length, 3);
      expect(parsed.lines[0].startTimeMs, 5500); // 5000 + 500 offset
      expect(parsed.lines[0].text, 'چاندنی رات میں دل کی صدا');
      expect(parsed.lines[1].startTimeMs, 13000);
      expect(parsed.lines[2].startTimeMs, 25750);
    });

    test('builds timing index from Stage 6 UserLyricsModel without mutating it', () {
      final now = DateTime.utc(2026, 12, 22);
      final userLyrics = UserLyricsModel(
        id: 'uly_sync_1',
        userId: 'user_1',
        title: 'Synced Draft',
        lyricsText: '[00:03.00]First\n[00:08.00]Second',
        originalLyricsText: '[00:03.00]First\n[00:08.00]Second',
        syncedLines: const <UserLyricsSyncedLineModel>[
          UserLyricsSyncedLineModel(
            lineIndex: 0,
            text: 'First',
            startTimeMs: 3000,
          ),
          UserLyricsSyncedLineModel(
            lineIndex: 1,
            text: 'Second',
            startTimeMs: 8000,
          ),
        ],
        createdAt: now,
        updatedAt: now,
      );
      final idx = syncService.buildIndexFromUserLyrics(userLyrics);
      final snap = syncService.evaluate(
        index: idx,
        position: const Duration(seconds: 9),
        isSynchronized: true,
      );
      expect(snap.activeLineIndex, 1);
      expect(snap.nextLineIndex, -1);
    });
  });

  group('Phase 6 Stage 1 — Provider Tests: LyricsProvider Playback Integration', () {
    final track1Lyrics = LyricsModel(
      trackId: 'trk_1',
      isSynchronized: true,
      lines: const <LyricsLineModel>[
        LyricsLineModel(startTimeMs: 2000, endTimeMs: 6000, text: 'Verse 1'),
        LyricsLineModel(startTimeMs: 6000, endTimeMs: 12000, text: 'Verse 2'),
        LyricsLineModel(startTimeMs: 12000, endTimeMs: 18000, text: 'Chorus'),
      ],
    );

    test('handles stream updates, pause freeze, seek override, resume, completion, and cleanup', () async {
      final repo = _FakeSyncLyricsRepository()..lyricsByTrack['trk_1'] = track1Lyrics;
      final provider = LyricsProvider(repository: repo);
      await provider.loadLyrics('trk_1');

      final posCtrl = StreamController<Duration>();
      final statusCtrl = StreamController<PlaybackStatus>();
      final doneCtrl = StreamController<void>();

      provider.bindPlaybackStreams(
        positionStream: posCtrl.stream,
        statusStream: statusCtrl.stream,
        completedStream: doneCtrl.stream,
      );
      expect(provider.hasPlaybackStreamBinding, isTrue);

      statusCtrl.add(PlaybackStatus.playing);
      posCtrl.add(const Duration(milliseconds: 3000));
      await Future<void>.delayed(Duration.zero);
      expect(provider.activeLineIndex, 0);
      expect(provider.nextLineIndex, 1);
      expect(provider.syncStatus, LyricsSyncStatus.syncing);

      // Pause: stray non-seek ticks must NOT advance active line
      statusCtrl.add(PlaybackStatus.paused);
      await Future<void>.delayed(Duration.zero);
      expect(provider.syncStatus, LyricsSyncStatus.paused);

      var notifyCount = 0;
      provider.addListener(() => notifyCount++);
      posCtrl.add(const Duration(milliseconds: 9000));
      await Future<void>.delayed(Duration.zero);
      expect(provider.activeLineIndex, 0); // Frozen while paused
      expect(notifyCount, 0); // Zero unnecessary notifications!

      // Explicit seek while paused updates immediately
      provider.syncToPosition(const Duration(milliseconds: 13000), isSeek: true);
      expect(provider.activeLineIndex, 2);
      expect(provider.syncStatus, LyricsSyncStatus.paused);

      // Resume continues from real playback position
      statusCtrl.add(PlaybackStatus.playing);
      await Future<void>.delayed(Duration.zero);
      expect(provider.syncStatus, LyricsSyncStatus.syncing);

      // Completion
      doneCtrl.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(provider.syncStatus, LyricsSyncStatus.completed);
      expect(provider.activeLineIndex, 2);

      // Cleanup on unbind & dispose
      provider.unbindPlaybackStreams();
      expect(provider.hasPlaybackStreamBinding, isFalse);

      await posCtrl.close();
      await statusCtrl.close();
      await doneCtrl.close();
      provider.dispose();
    });

    test('onTrackChanged resets sync state and protects against stale async lyrics responses', () async {
      final repo = _FakeSyncLyricsRepository();
      final track1Completer = Completer<LyricsModel?>();
      repo.pendingCompleters['trk_old'] = track1Completer;
      repo.lyricsByTrack['trk_new'] = LyricsModel(
        trackId: 'trk_new',
        isSynchronized: true,
        lines: const <LyricsLineModel>[
          LyricsLineModel(startTimeMs: 1000, endTimeMs: 4000, text: 'New Track Line'),
        ],
      );

      final provider = LyricsProvider(repository: repo);
      final oldLoad = provider.loadLyrics('trk_old');

      // Track changes before trk_old completes
      provider.onTrackChanged('trk_new');
      await provider.loadLyrics('trk_new', initialPosition: const Duration(seconds: 2));
      expect(provider.lyrics?.trackId, 'trk_new');
      expect(provider.activeLineIndex, 0);

      // Late completion of trk_old MUST NOT overwrite trk_new
      track1Completer.complete(track1Lyrics);
      await oldLoad;
      expect(provider.lyrics?.trackId, 'trk_new');
      expect(provider.lyrics?.lines.first.text, 'New Track Line');
    });

    test('suppresses redundant notifyListeners calls when active line and progress barely move', () async {
      final repo = _FakeSyncLyricsRepository()..lyricsByTrack['trk_1'] = track1Lyrics;
      final provider = LyricsProvider(repository: repo);
      await provider.loadLyrics('trk_1');
      provider.onPlaybackStatusChanged(PlaybackStatus.playing);
      provider.syncToPosition(const Duration(milliseconds: 2000));

      var notifications = 0;
      provider.addListener(() => notifications++);

      // 10ms delta on a 4000ms line is 0.0025 progress (< 0.02 threshold) -> no rebuild
      provider.syncToPosition(const Duration(milliseconds: 2010));
      expect(notifications, 0);

      // Moving to next line triggers notification
      provider.syncToPosition(const Duration(milliseconds: 6500));
      expect(notifications, 1);
      expect(provider.activeLineIndex, 1);
    });
  });

  group('Phase 6 Stage 1 — Widget Tests: SynchronizedLyricsScreen & Urdu/Roman RTL/LTR', () {
    testWidgets('highlights active line on playback updates, preserves pause, and keeps Urdu/Roman RTL/LTR', (
      tester,
    ) async {
      final repo = _FakeSyncLyricsRepository()
        ..lyricsByTrack['trk_ur'] = LyricsModel(
          trackId: 'trk_ur',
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
              endTimeMs: 12000,
              text: 'رات کی خاموشی میں',
            ),
          ],
        );

      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'valid-jwt',
      );
      await provider.loadLyrics('trk_ur');

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: SynchronizedLyricsScreen(trackId: 'trk_ur'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Advance playback to line 0
      provider.onPlaybackStatusChanged(PlaybackStatus.playing);
      provider.syncToPosition(const Duration(milliseconds: 3000));
      await tester.pump();

      final lineWidgets = tester
          .widgetList<LyricsLineWidget>(find.byType(LyricsLineWidget))
          .toList();
      expect(lineWidgets.length, 2);
      expect(lineWidgets[0].isActive, isTrue);
      expect(lineWidgets[1].isActive, isFalse);
      expect(lineWidgets[0].textDirection, TextDirection.rtl);

      // Pause and verify stray tick keeps line 0 active
      provider.onPlaybackStatusChanged(PlaybackStatus.paused);
      provider.syncToPosition(const Duration(milliseconds: 8000));
      await tester.pump();
      expect(
        tester
            .widgetList<LyricsLineWidget>(find.byType(LyricsLineWidget))
            .first
            .isActive,
        isTrue,
      );

      // Explicit seek to line 1 updates highlight immediately
      provider.syncToPosition(const Duration(milliseconds: 8000), isSeek: true);
      await tester.pump();
      final afterSeek = tester
          .widgetList<LyricsLineWidget>(find.byType(LyricsLineWidget))
          .toList();
      expect(afterSeek[0].isActive, isFalse);
      expect(afterSeek[1].isActive, isTrue);

      // Switch to Roman Urdu (LTR) without breaking active line or timestamps
      await provider.setUrduSynchronizedScript(useRomanUrdu: true);
      await tester.pumpAndSettle();
      final romanWidgets = tester
          .widgetList<LyricsLineWidget>(find.byType(LyricsLineWidget))
          .toList();
      expect(romanWidgets[1].isActive, isTrue);
      expect(romanWidgets[1].textDirection, TextDirection.ltr);
      expect(provider.lyrics!.lines[1].startTimeMs, 6000);
    });
  });
}
