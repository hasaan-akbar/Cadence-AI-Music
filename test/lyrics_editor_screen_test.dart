import 'dart:async';

import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/lyrics_editor_screen.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/features/music_player/providers/player_provider.dart';
import 'package:cadence_ai/features/music_player/repositories/player_repository.dart';
import 'package:cadence_ai/features/music_player/services/audio_player_service.dart';
import 'package:cadence_ai/features/music_player/services/audio_session_service.dart';
import 'package:cadence_ai/features/music_player/services/playback_service.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:cadence_ai/shared/enums/repeat_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _StubSession extends AudioSessionService {
  final StreamController<void> _noisy = StreamController<void>.broadcast();
  final StreamController<AudioFocusInterruption> _interruptions =
      StreamController<AudioFocusInterruption>.broadcast();

  @override
  Stream<void> get becomingNoisyStream => _noisy.stream;

  @override
  Stream<AudioFocusInterruption> get interruptionStream =>
      _interruptions.stream;

  @override
  Future<bool> configureAudioSession() async => true;

  @override
  Future<void> deactivateAudioSession() async {}

  @override
  Future<void> dispose() async {
    await _noisy.close();
    await _interruptions.close();
  }
}

class _StubAudioPlayer extends AudioPlayerService {
  final StreamController<Duration> positionCtrl =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> bufferedCtrl =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> durationCtrl =
      StreamController<Duration>.broadcast();
  final StreamController<PlaybackStatus> statusCtrl =
      StreamController<PlaybackStatus>.broadcast();
  final StreamController<void> completedCtrl =
      StreamController<void>.broadcast();

  @override
  Stream<Duration> get positionStream => positionCtrl.stream;

  @override
  Stream<Duration> get bufferedPositionStream => bufferedCtrl.stream;

  @override
  Stream<Duration> get durationStream => durationCtrl.stream;

  @override
  Stream<PlaybackStatus> get statusStream => statusCtrl.stream;

  @override
  Stream<void> get completedStream => completedCtrl.stream;

  @override
  Future<Duration?> loadTrack(
    TrackModel track, {
    Map<String, String>? headers,
  }) async {
    durationCtrl.add(track.duration);
    return track.duration;
  }

  @override
  Future<void> play() async => statusCtrl.add(PlaybackStatus.playing);

  @override
  Future<void> pause() async => statusCtrl.add(PlaybackStatus.paused);

  @override
  Future<void> seek(Duration position) async => positionCtrl.add(position);

  @override
  Future<void> setVolume(double volume) async {}

  @override
  Future<void> setLoopMode(PlayerRepeatMode mode) async {}

  @override
  Future<void> stop() async => statusCtrl.add(PlaybackStatus.idle);

  @override
  Future<void> dispose() async {
    await positionCtrl.close();
    await bufferedCtrl.close();
    await durationCtrl.close();
    await statusCtrl.close();
    await completedCtrl.close();
  }
}

class _RecordingLyricsRepository extends LyricsRepository {
  _RecordingLyricsRepository(this.initial);

  final LyricsModel? initial;
  int createCalls = 0;
  int updateCalls = 0;
  LyricsModel? lastSavedDraft;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async => initial;

  @override
  Future<LyricsModel> savePersonalVersion({
    required String trackId,
    required LyricsModel draft,
    required String accessToken,
  }) async {
    createCalls++;
    lastSavedDraft = draft;
    return LyricsModel(
      lyricsId: 'lyr_personal_$createCalls',
      trackId: trackId,
      versionName: draft.versionName,
      parentVersionId: draft.parentVersionId,
      timingStatus: draft.timingStatus,
      language: draft.language,
      outputMode: draft.outputMode,
      isSynchronized: draft.isSynchronized,
      isAiGenerated: draft.isAiGenerated,
      sourceLabel: 'Personal Edit',
      hasPersonalVersion: true,
      versionNumber: createCalls,
      lines: draft.lines,
      updatedAt: DateTime.utc(2026, 12, 12),
    );
  }

  @override
  Future<LyricsModel> updatePersonalVersion({
    required String trackId,
    required String lyricsId,
    required LyricsModel draft,
    required String accessToken,
  }) async {
    updateCalls++;
    lastSavedDraft = draft;
    return LyricsModel(
      lyricsId: lyricsId,
      trackId: trackId,
      versionName: draft.versionName,
      parentVersionId: draft.parentVersionId,
      timingStatus: draft.timingStatus,
      language: draft.language,
      outputMode: draft.outputMode,
      isSynchronized: draft.isSynchronized,
      isAiGenerated: draft.isAiGenerated,
      sourceLabel: 'Personal Edit',
      hasPersonalVersion: true,
      versionNumber: draft.versionNumber,
      lines: draft.lines,
      updatedAt: DateTime.utc(2026, 12, 12),
    );
  }
}

const TrackModel _editorTrack = TrackModel(
  id: 'trk_ed_1',
  title: 'Midnight Resonance',
  artistId: 'art_1',
  artistName: 'Kaelen Vance',
  audioUrl: '/api/v1/media/trk_ed_1/stream',
  durationSeconds: 200,
);

const LyricsModel _canonicalDraftSource = LyricsModel(
  lyricsId: 'lyr_canon_ed',
  trackId: 'trk_ed_1',
  versionName: 'Original Lyrics',
  language: MusicLanguage.urdu,
  outputMode: LyricsOutputMode.roman,
  isSynchronized: true,
  isAiGenerated: true,
  sourceLabel: 'Cadence AI Lyrics',
  hasPersonalVersion: false,
  versionNumber: 1,
  lines: <LyricsLineModel>[
    LyricsLineModel(
      startTimeMs: 0,
      endTimeMs: 10000,
      text: 'Drifting past the neon rain,',
      romanText: 'Neon barish ke paar,',
    ),
    LyricsLineModel(
      startTimeMs: 10000,
      endTimeMs: 22000,
      text: 'Signals burning in the dark,',
      romanText: 'Andhere mein isharay,',
    ),
  ],
);

void main() {
  testWidgets(
    'LyricsEditorScreen enforces sign-in gate for guests (SRS BR-001)',
    (tester) async {
      final repo = _RecordingLyricsRepository(_canonicalDraftSource);
      final provider = LyricsProvider(repository: repo);

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: LyricsEditorScreen(trackId: 'trk_ed_1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sign In Required'), findsOneWidget);
      expect(repo.createCalls, 0);
    },
  );

  testWidgets(
    'LyricsEditorScreen blocks editing when no lyrics exist yet (SRS §6.3)',
    (tester) async {
      final repo = _RecordingLyricsRepository(null);
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'jwt_token',
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: LyricsEditorScreen(trackId: 'trk_empty'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Lyrics to Edit'), findsOneWidget);
    },
  );

  testWidgets(
    'LyricsEditorScreen edits lines, marks timing stale, supports undo/redo, live timestamp stamp, protected canonical save (POST), and personal update (PUT)',
    (tester) async {
      final audio = _StubAudioPlayer();
      final player = PlayerProvider(
        repository: PlayerRepository(
          playbackService: PlaybackService(
            audioPlayerService: audio,
            audioSessionService: _StubSession(),
          ),
        ),
      );
      await player.playTrack(_editorTrack);
      audio.positionCtrl.add(const Duration(seconds: 14));

      final repo = _RecordingLyricsRepository(_canonicalDraftSource);
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'jwt_token',
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<PlayerProvider>.value(value: player),
            ChangeNotifierProvider<LyricsProvider>.value(value: provider),
          ],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: const LyricsEditorScreen(trackId: 'trk_ed_1'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Protected lyrics notice is shown and Update Current selector is hidden for canonical lyrics.
      expect(
        find.byKey(const Key('lyrics_editor_private_notice')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('lyrics_editor_save_mode_selector')),
        findsNothing,
      );

      // Edit line 0 text -> automatically marks line 0 timing as stale (SRS §6.3).
      await tester.enterText(
        find.byKey(const ValueKey<String>('line_text_0_0')),
        'Drifting past the violet rain,',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('lyrics_editor_stale_badge_0')),
        findsOneWidget,
      );

      // Undo reverts the edit and clears the stale badge; Redo restores it.
      await tester.tap(find.byKey(const Key('lyrics_editor_undo_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('lyrics_editor_stale_badge_0')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('lyrics_editor_redo_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('lyrics_editor_stale_badge_0')),
        findsOneWidget,
      );

      // Stamp live playback timestamp (14s) on selected line 0 -> clears stale flag!
      await tester.tap(find.byKey(const Key('lyrics_editor_stamp_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('lyrics_editor_stale_badge_0')),
        findsNothing,
      );

      // Save canonical edits -> creates a NEW personal version via POST (never overwrites canonical).
      await tester.enterText(
        find.byKey(const Key('lyrics_editor_version_name_field')),
        'Violet Rain Fix',
      );
      await tester.tap(find.byKey(const Key('lyrics_editor_save_button')));
      await tester.pumpAndSettle();
      expect(repo.createCalls, 1);
      expect(repo.updateCalls, 0);
      expect(repo.lastSavedDraft?.parentVersionId, 'lyr_canon_ed');
      expect(repo.lastSavedDraft?.lines.first.startTimeMs, 14000);
      expect(provider.lyrics?.hasPersonalVersion, isTrue);

      // Now editing the user's own personal version exposes Update Current vs Save as New.
      expect(
        find.byKey(const Key('lyrics_editor_save_mode_selector')),
        findsOneWidget,
      );

      // Duplicate line 0 and save -> invokes PUT updatePersonalVersion on user's owned version.
      await tester.ensureVisible(
        find.byKey(const Key('lyrics_editor_duplicate_line_0')),
      );
      await tester.tap(find.byKey(const Key('lyrics_editor_duplicate_line_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('lyrics_editor_save_button')));
      await tester.pumpAndSettle();
      expect(repo.updateCalls, 1);
      expect(repo.lastSavedDraft?.lines, hasLength(3));

      player.dispose();
    },
  );
}
