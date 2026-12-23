import 'dart:async';

import 'package:cadence_ai/features/lyrics/models/lyrics_identification_result.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _FakeLyricsRepository extends LyricsRepository {
  _FakeLyricsRepository({required this.onIdentify});

  final Future<LyricsIdentificationResult> Function(TrackModel track) onIdentify;
  int identifyCallCount = 0;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async => null;

  @override
  Future<LyricsIdentificationResult> identifyLyricsForTrack({
    required TrackModel track,
    required String accessToken,
  }) {
    identifyCallCount++;
    return onIdentify(track);
  }
}

TrackModel _sampleTrack({
  String id = 'trk_1',
  String title = 'Blinding Lights',
  String artist = 'The Weeknd',
}) {
  return TrackModel(
    id: id,
    title: title,
    artistId: 'art_1',
    artistName: artist,
    albumTitle: 'After Hours',
    audioUrl: 'https://example.com/audio.mp3',
    durationSeconds: 200,
  );
}

void main() {
  group('Stage 2 Flutter Lyrics Identification & Retrieval', () {
    test('transitions through loading to found state and deduplicates repeat calls', () async {
      final completer = Completer<LyricsIdentificationResult>();
      final repo = _FakeLyricsRepository(onIdentify: (_) => completer.future);
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'jwt-token',
      );
      final track = _sampleTrack();

      final future = provider.identifyLyricsForTrack(track);
      expect(provider.isLoading, isTrue);

      completer.complete(
        const LyricsIdentificationResult(
          trackId: 'trk_1',
          status: LyricsIdentificationStatus.found,
          lyricsText: 'Line one\nLine two',
          syncedLyrics: '[00:05.00] Line one\n[00:10.00] Line two',
          provider: 'lrclib',
          allowsFullLyrics: true,
          attribution: 'Lyrics provided by LRCLIB',
        ),
      );
      await future;

      expect(provider.isLoading, isFalse);
      expect(provider.hasLyrics, isTrue);
      expect(provider.lyrics!.lines.length, equals(2));
      expect(provider.lyrics!.isSynchronized, isTrue);
      expect(provider.attributionText, equals('Lyrics provided by LRCLIB'));
      expect(repo.identifyCallCount, equals(1));

      // Repeating for the same track without force must not re-query backend.
      await provider.identifyLyricsForTrack(track);
      expect(repo.identifyCallCount, equals(1));
    });

    test('handles not_found, provider_unavailable, and incomplete metadata states', () async {
      final notFoundRepo = _FakeLyricsRepository(
        onIdentify: (_) async => const LyricsIdentificationResult(
          trackId: 'trk_nf',
          status: LyricsIdentificationStatus.notFound,
          message: 'No reliable lyrics match was found.',
        ),
      );
      final provider = LyricsProvider(
        repository: notFoundRepo,
        readAccessToken: () async => 'jwt-token',
      );

      await provider.identifyLyricsForTrack(_sampleTrack(id: 'trk_nf'));
      expect(provider.isNotFound, isTrue);
      expect(provider.hasLyrics, isFalse);

      // Incomplete metadata skips network call entirely.
      await provider.identifyLyricsForTrack(
        _sampleTrack(id: 'trk_inc', title: '   ', artist: 'Unknown Artist'),
      );
      expect(provider.isInsufficientMetadata, isTrue);
      expect(notFoundRepo.identifyCallCount, equals(1));

      // Provider unavailable sets clear unavailable state & message.
      final unavailableRepo = _FakeLyricsRepository(
        onIdentify: (_) async => const LyricsIdentificationResult(
          trackId: 'trk_unavail',
          status: LyricsIdentificationStatus.providerUnavailable,
          message: 'Lyrics provider is temporarily unavailable.',
        ),
      );
      final unavailProvider = LyricsProvider(
        repository: unavailableRepo,
        readAccessToken: () async => 'jwt-token',
      );
      await unavailProvider.identifyLyricsForTrack(
        _sampleTrack(id: 'trk_unavail'),
      );
      expect(unavailProvider.isProviderUnavailable, isTrue);
      expect(unavailProvider.errorMessage, contains('unavailable'));
    });

    test('ignores outdated responses when currently playing track changes', () async {
      final firstCompleter = Completer<LyricsIdentificationResult>();
      final secondCompleter = Completer<LyricsIdentificationResult>();
      final repo = _FakeLyricsRepository(
        onIdentify: (track) =>
            track.id == 'trk_first' ? firstCompleter.future : secondCompleter.future,
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'jwt-token',
      );

      final firstFuture = provider.identifyLyricsForTrack(
        _sampleTrack(id: 'trk_first', title: 'First Song'),
      );
      final secondFuture = provider.identifyLyricsForTrack(
        _sampleTrack(id: 'trk_second', title: 'Second Song'),
      );

      // Second track finishes first, then first track resolves late.
      secondCompleter.complete(
        const LyricsIdentificationResult(
          trackId: 'trk_second',
          status: LyricsIdentificationStatus.found,
          lyricsText: 'Second song lyrics',
          allowsFullLyrics: true,
        ),
      );
      await secondFuture;

      firstCompleter.complete(
        const LyricsIdentificationResult(
          trackId: 'trk_first',
          status: LyricsIdentificationStatus.found,
          lyricsText: 'Stale first song lyrics',
          allowsFullLyrics: true,
        ),
      );
      await firstFuture;

      expect(provider.loadedTrackId, equals('trk_second'));
      expect(provider.lyrics?.lines.first.text, equals('Second song lyrics'));
    });

    testWidgets('SynchronizedLyricsScreen renders provider unavailable UI state', (
      WidgetTester tester,
    ) async {
      final repo = _FakeLyricsRepository(
        onIdentify: (_) async => const LyricsIdentificationResult(
          trackId: 'trk_ui',
          status: LyricsIdentificationStatus.providerUnavailable,
          message: 'Lyrics provider is temporarily unavailable.',
        ),
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'jwt-token',
      );
      await provider.identifyLyricsForTrack(_sampleTrack(id: 'trk_ui'));

      await tester.pumpWidget(
        ChangeNotifierProvider<LyricsProvider>.value(
          value: provider,
          child: const MaterialApp(
            home: SynchronizedLyricsScreen(trackId: 'trk_ui'),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Lyrics Provider Unavailable'), findsOneWidget);
      expect(find.byKey(const Key('lyrics_retry_button')), findsOneWidget);
    });
  });
}
