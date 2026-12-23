import 'dart:async';

import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_generation_provider.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_playback_sync_provider.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/providers/personal_lyrics_library_provider.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_sync_service.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TD-05: LyricsProvider modularization', () {
    test(
      'LyricsPlaybackSyncProvider synchronizes lines and cleans up bound streams on dispose',
      () async {
        final sync = LyricsPlaybackSyncProvider();
        final positionController = StreamController<Duration>.broadcast();
        final statusController = StreamController<PlaybackStatus>.broadcast();

        final lyrics = LyricsModel(
          lyricsId: 'lyr_1',
          trackId: 'trk_1',
          isSynchronized: true,
          lines: const <LyricsLineModel>[
            LyricsLineModel(
              startTimeMs: 2000,
              endTimeMs: 5000,
              text: 'Line one',
            ),
            LyricsLineModel(
              startTimeMs: 5000,
              endTimeMs: 9000,
              text: 'Line two',
            ),
          ],
        );

        sync.setTrackLyrics(lyrics);
        sync.bindPlaybackStreams(
          positionStream: positionController.stream,
          statusStream: statusController.stream,
        );
        expect(sync.hasPlaybackStreamBinding, isTrue);

        positionController.add(const Duration(seconds: 3));
        await Future<void>.delayed(Duration.zero);
        expect(sync.activeLineIndex, 0);
        expect(sync.nextLineIndex, 1);
        expect(sync.syncStatus, LyricsSyncStatus.syncing);

        statusController.add(PlaybackStatus.paused);
        await Future<void>.delayed(Duration.zero);
        expect(sync.isPlaybackPaused, isTrue);

        sync.dispose();
        expect(sync.hasPlaybackStreamBinding, isFalse);
        await positionController.close();
        await statusController.close();
      },
    );

    test(
      'LyricsGenerationProvider validates short theme and clears session state cleanly',
      () async {
        final gen = LyricsGenerationProvider();
        await gen.generateOriginalLyrics(
          const LyricsGenerationRequestModel(theme: 'ab'),
        );
        expect(gen.isGenerationInvalidRequest, isTrue);
        expect(gen.generationErrorMessage, isNotNull);

        gen.clearGeneratedLyrics();
        expect(gen.isGenerationInvalidRequest, isFalse);
        expect(gen.generationErrorMessage, isNull);
        gen.dispose();
      },
    );

    test(
      'LyricsProvider facade delegates to injected child providers without disposing external instances',
      () {
        final playbackSync = LyricsPlaybackSyncProvider();
        final generation = LyricsGenerationProvider();
        final library = PersonalLyricsLibraryProvider();

        final facade = LyricsProvider(
          playbackSyncProvider: playbackSync,
          generationProvider: generation,
          libraryProvider: library,
        );
        var facadeNotifications = 0;
        facade.addListener(() => facadeNotifications++);

        playbackSync.updateActiveLine(2);
        expect(facade.activeLineIndex, 2);
        expect(facadeNotifications, 1);

        facade.dispose();
        // External child providers must remain usable after facade disposal.
        playbackSync.updateActiveLine(3);
        expect(playbackSync.activeLineIndex, 3);
        expect(facadeNotifications, 1);

        playbackSync.dispose();
        generation.dispose();
        library.dispose();
      },
    );
  });
}
