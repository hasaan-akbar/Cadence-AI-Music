import 'dart:async';

import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/core/routing/route_names.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_identification_result.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/features/lyrics/services/track_lyrics_context_analyzer.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/shared/enums/audio_source_type.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _OneClickFakeLyricsRepository extends LyricsRepository {
  _OneClickFakeLyricsRepository({this.onGenerate});

  final Future<LyricsGenerationResultModel> Function(
    LyricsGenerationRequestModel request,
  )?
  onGenerate;

  int generateCalls = 0;
  int identifyCalls = 0;
  LyricsGenerationRequestModel? lastGenerationRequest;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    return null;
  }

  @override
  Future<LyricsIdentificationResult> identifyLyricsForTrack({
    required TrackModel track,
    required String accessToken,
  }) async {
    identifyCalls++;
    return LyricsIdentificationResult(
      trackId: track.id,
      status: LyricsIdentificationStatus.notFound,
      message: 'No synced lyrics found.',
    );
  }

  @override
  Future<LyricsGenerationResultModel> generateOriginalLyrics({
    required LyricsGenerationRequestModel request,
    required String accessToken,
  }) async {
    generateCalls++;
    lastGenerationRequest = request;
    if (onGenerate != null) return onGenerate!(request);
    return const LyricsGenerationResultModel(
      status: LyricsGenerationStatus.generated,
      title: 'Midnight Echoes',
      lyrics:
          '[Verse 1]\nNeon rivers flow beneath the midnight rain\n\n'
          '[Chorus]\nHold the melody until the morning light',
      genre: 'Indie',
      mood: 'Nostalgic',
      language: 'English',
      languageCode: 'en',
      structure: <String>['Verse 1', 'Chorus'],
      provider: 'groq',
      model: 'llama-3.3-70b-versatile',
    );
  }
}

void main() {
  group('TrackLyricsContextAnalyzer — Automatic Song Analysis', () {
    test('extracts online track metadata and infers length, language, and mood', () {
      const track = TrackModel(
        id: 'trk_online_1',
        title: 'Starlight Horizon',
        artistId: 'art_1',
        artistName: 'Nova Pulse',
        albumTitle: 'Afterglow',
        audioUrl: 'https://cdn.example.com/starlight.mp3',
        durationSeconds: 120,
        language: MusicLanguage.english,
        sourceType: AudioSourceType.jamendo,
        genre: 'Electronic',
        releaseDate: '2025-04-12',
      );

      final request = TrackLyricsContextAnalyzer.buildRequest(
        track,
        energy: 0.82,
      );

      expect(request.isAutoAnalyze, isTrue);
      expect(request.theme, isNull);
      expect(request.length, equals('short'));
      expect(request.language, equals('en'));
      expect(request.mood, equals('Energetic'));
      expect(request.trackContext?.trackId, equals('trk_online_1'));
      expect(request.trackContext?.title, equals('Starlight Horizon'));
      expect(request.trackContext?.artist, equals('Nova Pulse'));
      expect(request.trackContext?.album, equals('Afterglow'));
      expect(request.trackContext?.releaseYear, equals(2025));
      expect(request.trackContext?.sourceType, equals('jamendo'));
      expect(request.trackContext?.energy, equals(0.82));
    });

    test('cleans local storage filename metadata without uploading audio files', () {
      const localTrack = TrackModel(
        id: 'local_99',
        title: 'Late_Night_Acoustic_Demo.mp3',
        artistId: '',
        artistName: 'Unknown Artist',
        albumTitle: 'Local Device',
        audioUrl: 'content://media/external/audio/media/99',
        durationSeconds: 280,
        sourceType: AudioSourceType.local,
      );

      final request = TrackLyricsContextAnalyzer.buildRequest(localTrack);

      expect(request.isAutoAnalyze, isTrue);
      expect(request.trackContext?.title, equals('Late Night Acoustic Demo'));
      expect(request.trackContext?.artist, isNull);
      expect(request.trackContext?.album, isNull);
      expect(request.trackContext?.sourceType, equals('local'));
      expect(request.length, equals('long'));
      // Verify no file path or audio binary URI is transmitted in the API payload.
      final payloadJson = request.toApiPayload().toString();
      expect(payloadJson, isNot(contains('content://')));
    });

    test('handles missing metadata gracefully and detects Urdu script automatically', () {
      const missingMeta = TrackModel(
        id: 'local_missing',
        title: 'Untitled Track',
        artistId: '',
        artistName: 'Unknown Artist',
        audioUrl: '/storage/emulated/0/Music/track01.mp3',
        sourceType: AudioSourceType.local,
      );
      final fallbackReq = TrackLyricsContextAnalyzer.buildRequest(missingMeta);
      expect(fallbackReq.isAutoAnalyze, isTrue);
      expect(fallbackReq.trackContext?.title, isNull);
      expect(fallbackReq.trackContext?.artist, isNull);
      expect(fallbackReq.language, equals('en'));

      const urduTrack = TrackModel(
        id: 'local_ur',
        title: 'رات کی خاموشی',
        artistId: '',
        artistName: 'Unknown Artist',
        audioUrl: '/storage/emulated/0/Music/ur.mp3',
        sourceType: AudioSourceType.local,
      );
      final urduReq = TrackLyricsContextAnalyzer.buildRequest(urduTrack);
      expect(urduReq.language, equals('ur'));
    });
  });

  group('LyricsProvider — One-Click Generation & Track Association Safety', () {
    test('prevents duplicate simultaneous generation requests for the same track', () async {
      final completer = Completer<LyricsGenerationResultModel>();
      final repo = _OneClickFakeLyricsRepository(
        onGenerate: (_) => completer.future,
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'jwt-token',
      );
      const track = TrackModel(
        id: 'trk_dedup',
        title: 'Ocean Breeze',
        artistId: 'a1',
        artistName: 'Wave',
        audioUrl: 'https://cdn.example.com/ocean.mp3',
      );

      final first = provider.generateLyricsForTrack(track);
      final second = provider.generateLyricsForTrack(track);
      expect(provider.isGeneratingForTrack('trk_dedup'), isTrue);

      completer.complete(
        const LyricsGenerationResultModel(
          status: LyricsGenerationStatus.generated,
          title: 'Ocean Breeze',
          lyrics: '[Verse 1]\nSalt in the wind as the tide rolls in',
          genre: 'Indie',
          mood: 'Chill',
          language: 'English',
        ),
      );
      await Future.wait(<Future<LyricsModel?>>[first, second]);

      expect(repo.generateCalls, equals(1));
      expect(provider.lyrics?.trackId, equals('trk_dedup'));
      expect(provider.lyrics?.isAiGenerated, isTrue);
    });

    test('discards stale AI generation result when user switches to another track', () async {
      final completer = Completer<LyricsGenerationResultModel>();
      final repo = _OneClickFakeLyricsRepository(
        onGenerate: (_) => completer.future,
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'jwt-token',
      );
      const songA = TrackModel(
        id: 'trk_A',
        title: 'Song A',
        artistId: 'a',
        artistName: 'Artist A',
        audioUrl: 'https://cdn.example.com/a.mp3',
      );
      const songB = TrackModel(
        id: 'trk_B',
        title: 'Song B',
        artistId: 'b',
        artistName: 'Artist B',
        audioUrl: 'https://cdn.example.com/b.mp3',
      );

      final genFuture = provider.generateLyricsForTrack(songA);

      // User switches to Song B before Song A's AI generation finishes.
      await provider.loadLyrics(songB.id, force: true);

      completer.complete(
        const LyricsGenerationResultModel(
          status: LyricsGenerationStatus.generated,
          title: 'Song A Lyrics',
          lyrics: '[Verse 1]\nLyrics strictly belonging to Song A',
          genre: 'Pop',
          mood: 'Emotional',
          language: 'English',
        ),
      );
      await genFuture;

      expect(provider.loadedTrackId, equals('trk_B'));
      expect(provider.lyrics, isNull);
    });
  });

  group('SynchronizedLyricsScreen — One-Click Experience & Preserved Actions', () {
    testWidgets(
      'one-click AI Generate produces and displays lyrics directly without any manual form',
      (WidgetTester tester) async {
        final repo = _OneClickFakeLyricsRepository();
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );
        var openedEditorForTrack = '';

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: MaterialApp(
              onGenerateRoute: (settings) {
                if (settings.name == RouteNames.lyricsEditor) {
                  openedEditorForTrack = settings.arguments as String? ?? '';
                  return MaterialPageRoute<void>(
                    builder: (_) => const Scaffold(body: Text('Editor Opened')),
                  );
                }
                return null;
              },
              home: const SynchronizedLyricsScreen(trackId: 'trk_one_click'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Existing actions remain visible in empty state.
        expect(find.byKey(const Key('lyrics_empty_generate_button')), findsOneWidget);
        expect(find.byKey(const Key('lyrics_empty_edit_button')), findsOneWidget);
        expect(find.byKey(const Key('lyrics_empty_retry_button')), findsOneWidget);

        // Tap AI Generate Lyrics once — no questionnaire or dialog appears.
        await tester.tap(find.byKey(const Key('lyrics_empty_generate_button')));
        await tester.pumpAndSettle();

        expect(repo.generateCalls, equals(1));
        expect(find.byKey(const Key('lyrics_gen_theme_input')), findsNothing);
        expect(find.textContaining('Neon rivers flow beneath the midnight rain'), findsOneWidget);
        expect(find.text('AI-GENERATED LYRICS'), findsOneWidget);

        // User can immediately tap Edit Lyrics on the generated lyrics.
        await tester.tap(find.byKey(const Key('lyrics_edit_button')));
        await tester.pumpAndSettle();
        expect(openedEditorForTrack, equals('trk_one_click'));
      },
    );

    testWidgets(
      'shows clear retry option when AI generation fails and preserves Refresh Lyrics',
      (WidgetTester tester) async {
        var shouldFail = true;
        final repo = _OneClickFakeLyricsRepository(
          onGenerate: (_) async {
            if (shouldFail) {
              throw const NetworkException(
                'AI lyrics generation provider is temporarily unavailable.',
                statusCode: 503,
              );
            }
            return const LyricsGenerationResultModel(
              status: LyricsGenerationStatus.generated,
              title: 'Second Try',
              lyrics: '[Verse 1]\nRecovered lyrics after retry',
              genre: 'Pop',
              mood: 'Hopeful',
              language: 'English',
            );
          },
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_retry'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('lyrics_empty_generate_button')));
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('lyrics_ai_generation_error_state')), findsOneWidget);
        expect(find.byKey(const Key('lyrics_ai_retry_button')), findsOneWidget);
        expect(find.byKey(const Key('lyrics_gen_error_refresh_button')), findsOneWidget);

        shouldFail = false;
        await tester.tap(find.byKey(const Key('lyrics_ai_retry_button')));
        await tester.pumpAndSettle();

        expect(find.textContaining('Recovered lyrics after retry'), findsOneWidget);
      },
    );
  });
}
