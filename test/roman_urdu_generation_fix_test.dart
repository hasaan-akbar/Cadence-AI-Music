import 'package:cadence_ai/features/lyrics/models/lyrics_generation_models.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/screens/synchronized_lyrics_screen.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_lru_cache.dart';
import 'package:cadence_ai/features/music_player/models/track_model.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _RomanUrduFakeRepository extends LyricsRepository {
  _RomanUrduFakeRepository({this.onGenerate});

  final Future<LyricsGenerationResultModel> Function(
    LyricsGenerationRequestModel request,
  )?
  onGenerate;

  final List<LyricsGenerationRequestModel> requests =
      <LyricsGenerationRequestModel>[];

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async => null;

  @override
  Future<LyricsModel?> getLyricsVariantForTrack({
    required String trackId,
    required String displayLanguage,
    LyricsOutputMode? mode,
    String? accessToken,
  }) async => null;

  @override
  Future<LyricsGenerationResultModel> generateOriginalLyrics({
    required LyricsGenerationRequestModel request,
    required String accessToken,
  }) async {
    requests.add(request);
    if (onGenerate != null) return onGenerate!(request);
    final lang = request.displayLanguage ?? request.language;
    if (lang == 'roman_ur') {
      return const LyricsGenerationResultModel(
        status: LyricsGenerationStatus.generated,
        title: 'Raat Ki Roshni',
        lyrics:
            '[Verse 1]\nRaat ki khamoshi mein dil ki baat sun\n'
            'Teri yaadon ke saath mera safar hai junoon',
        genre: 'Pop',
        mood: 'Energetic',
        language: 'Roman Urdu',
        languageCode: 'roman_ur',
        sourceLanguage: 'roman_ur',
        displayLanguage: 'roman_ur',
        script: 'Roman Urdu',
        textDirection: 'ltr',
        provider: 'groq',
        model: 'openai/gpt-oss-120b',
      );
    }
    return const LyricsGenerationResultModel(
      status: LyricsGenerationStatus.generated,
      title: 'Midnight Lights',
      lyrics: '[Verse 1]\nNeon lights glowing on the midnight road',
      genre: 'Pop',
      mood: 'Energetic',
      language: 'English',
      languageCode: 'en',
      sourceLanguage: 'en',
      displayLanguage: 'en',
      script: 'Latin',
      textDirection: 'ltr',
      provider: 'groq',
      model: 'openai/gpt-oss-120b',
    );
  }
}

const _amplifierTrack = TrackModel(
  id: 'trk_amplifier_01',
  title: '01 Amplifier',
  artistId: 'art_imran',
  artistName: 'Imran Khan',
  audioUrl: 'https://cdn.example.com/amplifier.mp3',
  durationSeconds: 230,
  genre: 'Pop',
);

void main() {
  group('Roman Urdu AI Lyrics Generation — Flutter Pipeline', () {
    test(
      'honors explicit displayLanguage=roman_ur and Settings preferredLanguage=roman_ur',
      () async {
        final repo = _RomanUrduFakeRepository();
        final cache = LyricsLruCache();
        final provider = LyricsProvider(
          repository: repo,
          cache: cache,
          readAccessToken: () async => 'jwt-token',
          readPreferredLanguage: () => 'roman_ur',
        );

        final model = await provider.generateLyricsForTrack(_amplifierTrack);

        expect(model, isNotNull);
        expect(model!.language, equals(MusicLanguage.romanUrdu));
        expect(model.displayLanguage, equals('roman_ur'));
        expect(repo.requests.length, equals(1));
        final payload = repo.requests.first.toApiPayload();
        expect(payload['language'], equals('roman_ur'));
        expect(payload['displayLanguage'], equals('roman_ur'));
      },
    );

    test(
      'keeps English and Roman Urdu cache entries strictly separate',
      () async {
        final repo = _RomanUrduFakeRepository();
        final cache = LyricsLruCache();
        final provider = LyricsProvider(
          repository: repo,
          cache: cache,
          readAccessToken: () async => 'jwt-token',
        );

        final enModel = await provider.generateLyricsForTrack(
          _amplifierTrack,
          displayLanguage: 'en',
        );
        final romanModel = await provider.generateLyricsForTrack(
          _amplifierTrack,
          displayLanguage: 'roman_ur',
        );

        expect(enModel?.language, equals(MusicLanguage.english));
        expect(romanModel?.language, equals(MusicLanguage.romanUrdu));

        final enKey = LyricsLruCache.buildKey(
          trackId: _amplifierTrack.id,
          displayLanguage: 'en',
          isTranslation: false,
        );
        final romanKey = LyricsLruCache.buildKey(
          trackId: _amplifierTrack.id,
          displayLanguage: 'roman_ur',
          isTranslation: false,
        );
        expect(cache.get(enKey)?.language, equals(MusicLanguage.english));
        expect(cache.get(romanKey)?.language, equals(MusicLanguage.romanUrdu));
      },
    );

    test(
      'rejects English response for roman_ur request without interrupting playback',
      () async {
        final repo = _RomanUrduFakeRepository(
          onGenerate: (_) async => const LyricsGenerationResultModel(
            status: LyricsGenerationStatus.generated,
            title: 'Wrong English',
            lyrics: '[Verse 1]\nGeneric English pop lyrics',
            genre: 'Pop',
            mood: 'Emotional',
            language: 'English',
            languageCode: 'en',
            displayLanguage: 'en',
          ),
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        provider.onPlaybackStatusChanged(PlaybackStatus.playing);
        final result = await provider.generateLyricsForTrack(
          _amplifierTrack,
          displayLanguage: 'roman_ur',
        );

        expect(result, isNull);
        expect(provider.lyrics, isNull);
        expect(
          provider.generationStatus,
          equals(LyricsGenerationStatus.generationFailed),
        );
        expect(provider.generationErrorMessage, contains('Roman Urdu'));
        // User's requested language override is preserved and playback is untouched.
        expect(
          provider.displayLanguageOverrideForTrack(_amplifierTrack.id),
          equals('roman_ur'),
        );
        expect(provider.playbackStatus, equals(PlaybackStatus.playing));
      },
    );

    test(
      'explicit roman_ur override rejects Urdu-script (ur) response while keeping ur distinct',
      () async {
        final repo = _RomanUrduFakeRepository(
          onGenerate: (_) async => const LyricsGenerationResultModel(
            status: LyricsGenerationStatus.generated,
            title: 'رات کی خاموشی',
            lyrics: '[Verse 1]\nرات کی خاموشی میں تیری یاد آئی ہے',
            genre: 'Pop',
            mood: 'Emotional',
            language: 'Urdu',
            languageCode: 'ur',
            displayLanguage: 'ur',
            script: 'Urdu',
            textDirection: 'rtl',
          ),
        );
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        final result = await provider.generateLyricsForTrack(
          _amplifierTrack,
          displayLanguage: 'roman_ur',
        );

        expect(result, isNull);
        expect(provider.lyrics, isNull);
        expect(
          provider.generationStatus,
          equals(LyricsGenerationStatus.generationFailed),
        );
        expect(provider.generationErrorMessage, contains('Roman Urdu'));
      },
    );

    testWidgets(
      'SynchronizedLyricsScreen language selector lets user pick Roman Urdu and displays Roman Urdu',
      (tester) async {
        final repo = _RomanUrduFakeRepository();
        final provider = LyricsProvider(
          repository: repo,
          readAccessToken: () async => 'jwt-token',
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<LyricsProvider>.value(
            value: provider,
            child: const MaterialApp(
              home: SynchronizedLyricsScreen(trackId: 'trk_amplifier_01'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap language selector chip -> pick Roman Urdu.
        await tester.tap(find.byKey(const Key('lyrics_language_selector_button')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('lyrics_gen_lang_option_roman_ur')));
        await tester.pumpAndSettle();

        expect(repo.requests.length, equals(1));
        expect(repo.requests.first.displayLanguage, equals('roman_ur'));
        expect(find.text('Roman Urdu'), findsWidgets);
        expect(
          find.textContaining('Raat ki khamoshi mein dil ki baat sun'),
          findsOneWidget,
        );
      },
    );
  });
}
