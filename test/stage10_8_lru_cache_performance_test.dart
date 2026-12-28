import 'package:cadence_ai/core/network/network_exceptions.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_line_model.dart';
import 'package:cadence_ai/features/lyrics/models/lyrics_model.dart';
import 'package:cadence_ai/features/lyrics/providers/lyrics_provider.dart';
import 'package:cadence_ai/features/lyrics/repositories/lyrics_repository.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_lru_cache.dart';
import 'package:cadence_ai/features/lyrics/services/lyrics_sync_service.dart';
import 'package:cadence_ai/shared/enums/music_language.dart';
import 'package:cadence_ai/shared/enums/playback_status.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

LyricsModel _makeLyrics(
  String trackId, {
  String? lyricsId,
  MusicLanguage language = MusicLanguage.english,
  String? displayLanguage,
  bool isTranslation = false,
  bool hasPersonalVersion = false,
  bool isSynchronized = true,
  String lineText = 'Sample synchronized lyric line',
}) {
  return LyricsModel(
    lyricsId: lyricsId ?? 'lyr-$trackId-${displayLanguage ?? language.code}',
    trackId: trackId,
    language: language,
    sourceLanguage: 'en',
    displayLanguage: displayLanguage ?? language.code,
    isSynchronized: isSynchronized,
    isAiGenerated: !hasPersonalVersion,
    hasPersonalVersion: hasPersonalVersion,
    isTranslation: isTranslation,
    lyricsSource: hasPersonalVersion
        ? 'user_created'
        : (isTranslation ? 'ai_translation' : 'ai_generated'),
    lyricsType: isTranslation ? 'translation' : 'original',
    lines: <LyricsLineModel>[
      LyricsLineModel(startTimeMs: 5000, endTimeMs: 10000, text: lineText),
      LyricsLineModel(
        startTimeMs: 11000,
        endTimeMs: 16000,
        text: '$lineText 2',
      ),
    ],
  );
}

class _Stage108CountingRepository extends LyricsRepository {
  _Stage108CountingRepository({
    this.tracks = const <String, LyricsModel>{},
    this.networkDelay = Duration.zero,
    this.errorOnTrackId,
  });

  final Map<String, LyricsModel> tracks;
  Duration networkDelay;
  String? errorOnTrackId;

  int getLyricsCalls = 0;
  int translateCalls = 0;

  @override
  Future<LyricsModel?> getLyricsForTrack(
    String trackId, {
    LyricsOutputMode? mode,
    String? accessToken,
  }) async {
    getLyricsCalls++;
    if (networkDelay > Duration.zero) {
      await Future<void>.delayed(networkDelay);
    }
    if (errorOnTrackId == trackId) {
      throw const NetworkException('Simulated network failure', statusCode: 503);
    }
    return tracks[trackId];
  }

  @override
  Future<LyricsModel> translateLyrics({
    required Map<String, dynamic> payload,
    required String accessToken,
  }) async {
    translateCalls++;
    if (networkDelay > Duration.zero) {
      await Future<void>.delayed(networkDelay);
    }
    final target = payload['target_language'] as String;
    return _makeLyrics(
      payload['track_id'] as String,
      language: MusicLanguage.fromCode(target),
      displayLanguage: target,
      isTranslation: true,
      lineText: '[$target] Translated lyric',
    );
  }

  @override
  Future<LyricsModel> savePersonalVersion({
    required String trackId,
    required LyricsModel draft,
    required String accessToken,
  }) async {
    return LyricsModel(
      lyricsId: 'personal-v2-$trackId',
      trackId: trackId,
      language: draft.language,
      hasPersonalVersion: true,
      isSynchronized: draft.isSynchronized,
      lines: draft.lines,
    );
  }
}

void main() {
  group('Stage 10.8 — LyricsLruCache unit tests', () {
    test('evicts least recently used entry and updates access order on get()', () {
      final cache = LyricsLruCache(maxEntries: 2);
      final k1 = LyricsLruCache.buildKey(trackId: 't1');
      final k2 = LyricsLruCache.buildKey(trackId: 't2');
      final k3 = LyricsLruCache.buildKey(trackId: 't3');

      cache.put(k1, _makeLyrics('t1'));
      cache.put(k2, _makeLyrics('t2'));

      // Access t1 -> promotes t1 to most recently used; t2 becomes LRU
      expect(cache.get(k1)?.trackId, 't1');

      // Insert t3 -> evicts t2 (LRU), keeps t1 and t3
      cache.put(k3, _makeLyrics('t3'));
      expect(cache.length, 2);
      expect(cache.containsKey(k1), isTrue);
      expect(cache.containsKey(k2), isFalse);
      expect(cache.containsKey(k3), isTrue);
      expect(cache.metrics.hits, 1);
      expect(cache.metrics.evictions, 1);
    });

    test('separates original and translated variants & invalidates single variant safely', () {
      final cache = LyricsLruCache(maxEntries: 10);
      final origKey = LyricsLruCache.buildKey(
        trackId: 't1',
        displayLanguage: 'roman_ur',
        isTranslation: false,
      );
      final psKey = LyricsLruCache.buildKey(
        trackId: 't1',
        displayLanguage: 'ps',
        isTranslation: true,
      );
      final esKey = LyricsLruCache.buildKey(
        trackId: 't1',
        displayLanguage: 'es',
        isTranslation: true,
      );

      cache.put(origKey, _makeLyrics('t1', displayLanguage: 'roman_ur'));
      cache.put(
        psKey,
        _makeLyrics(
          't1',
          language: MusicLanguage.pashto,
          displayLanguage: 'ps',
          isTranslation: true,
        ),
      );
      cache.put(
        esKey,
        _makeLyrics(
          't1',
          language: MusicLanguage.spanish,
          displayLanguage: 'es',
          isTranslation: true,
        ),
      );

      // Invalidate only Pashto translation -> Original and Spanish remain intact
      expect(
        cache.invalidateVariant(
          trackId: 't1',
          displayLanguage: 'ps',
          isTranslation: true,
        ),
        isTrue,
      );
      expect(cache.containsKey(psKey), isFalse);
      expect(cache.containsKey(origKey), isTrue);
      expect(cache.containsKey(esKey), isTrue);
      expect(cache.metrics.invalidations, 1);
    });

    test('rejects incomplete/empty models and cleans user-specific entries on logout', () {
      final cache = LyricsLruCache(maxEntries: 10);
      final emptyModel = const LyricsModel(trackId: 't-empty', lines: <LyricsLineModel>[]);
      expect(cache.put('t-empty|orig|default', emptyModel), isFalse);
      expect(cache.length, 0);

      cache.put(
        LyricsLruCache.buildKey(trackId: 't-public'),
        _makeLyrics('t-public', hasPersonalVersion: false),
      );
      cache.put(
        LyricsLruCache.buildKey(trackId: 't-private'),
        _makeLyrics('t-private', hasPersonalVersion: true),
      );

      final removed = cache.invalidateUserSpecificEntries();
      expect(removed, 1);
      expect(cache.containsKey(LyricsLruCache.buildKey(trackId: 't-public')), isTrue);
      expect(cache.containsKey(LyricsLruCache.buildKey(trackId: 't-private')), isFalse);
    });
  });

  group('Stage 10.8 — LyricsProvider cache, deduplication, invalidation & sync', () {
    test('revisiting track and translation serves LRU cache with zero network calls and preserves sync', () async {
      final repo = _Stage108CountingRepository(
        tracks: <String, LyricsModel>{
          't1': _makeLyrics('t1', lineText: 'Track 1 original'),
          't2': _makeLyrics('t2', lineText: 'Track 2 original'),
        },
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'token',
      );
      addTearDown(provider.dispose);

      // Load t1 (miss) -> load t2 (miss) -> revisit t1 (hit!)
      await provider.loadLyrics('t1', initialPosition: const Duration(seconds: 6));
      expect(repo.getLyricsCalls, 1);
      expect(provider.activeLineIndex, 0);

      await provider.loadLyrics('t2');
      expect(repo.getLyricsCalls, 2);

      await provider.loadLyrics('t1', initialPosition: const Duration(seconds: 12));
      expect(repo.getLyricsCalls, 2); // Cache hit!
      expect(provider.cacheMetrics.hits, greaterThanOrEqualTo(1));
      expect(provider.activeLineIndex, 1); // Synced cleanly after cache hit

      // Translate to Pashto (miss) -> switch back to Original -> translate to Pashto again (cache hit!)
      provider.onPlaybackStatusChanged(PlaybackStatus.playing);
      await provider.translateCurrentLyrics('ps');
      expect(repo.translateCalls, 1);
      expect(provider.activeLineIndex, 1);

      provider.switchBackToOriginalLyrics();
      await provider.translateCurrentLyrics('ps');
      expect(repo.translateCalls, 1); // Zero extra translation API calls!
      expect(provider.playbackStatus, PlaybackStatus.playing);
    });

    test('deduplicates concurrent loadLyrics calls and never caches failed responses', () async {
      final repo = _Stage108CountingRepository(
        tracks: <String, LyricsModel>{'t-conc': _makeLyrics('t-conc')},
        networkDelay: const Duration(milliseconds: 40),
        errorOnTrackId: 't-fail',
      );
      final provider = LyricsProvider(repository: repo);
      addTearDown(provider.dispose);

      // Two simultaneous loads for the same track deduplicate to 1 repo call
      await Future.wait<void>(<Future<void>>[
        provider.loadLyrics('t-conc'),
        provider.loadLyrics('t-conc'),
      ]);
      expect(repo.getLyricsCalls, 1);

      // Failed request is never cached
      await provider.loadLyrics('t-fail');
      expect(provider.errorMessage, isNotNull);
      expect(provider.cachedLyricsCount, 1); // Only t-conc cached
    });

    test('personal edit invalidates stale cache and logout cleans user-specific entries', () async {
      final repo = _Stage108CountingRepository(
        tracks: <String, LyricsModel>{'t1': _makeLyrics('t1', lineText: 'Old line')},
      );
      final provider = LyricsProvider(
        repository: repo,
        readAccessToken: () async => 'token',
      );
      addTearDown(provider.dispose);

      await provider.loadLyrics('t1');
      final updatedDraft = _makeLyrics(
        't1',
        hasPersonalVersion: true,
        lineText: 'Edited personal line',
      );
      await provider.saveNewPersonalVersion(trackId: 't1', draft: updatedDraft);
      expect(provider.lyrics?.lines.first.text, 'Edited personal line');

      // Logout removes personal version from cache and clears active personal view
      provider.onUserLoggedOut();
      expect(provider.lyrics, isNull);
      expect(provider.cachedLyricsCount, 0);
    });
  });

  group('Stage 10.8 — Measured Performance Benchmarks', () {
    test('measures LRU cache hit vs miss latency, eviction throughput, and O(log n) sync lookup', () async {
      final repo = _Stage108CountingRepository(
        tracks: <String, LyricsModel>{'bench-1': _makeLyrics('bench-1')},
        networkDelay: const Duration(milliseconds: 25),
      );
      final provider = LyricsProvider(repository: repo);
      addTearDown(provider.dispose);

      final swMiss = Stopwatch()..start();
      await provider.loadLyrics('bench-1');
      swMiss.stop();

      // Switch away and come back to measure warm cache hit
      provider.onTrackChanged('other');
      final swHit = Stopwatch()..start();
      await provider.loadLyrics('bench-1');
      swHit.stop();

      expect(swHit.elapsedMicroseconds, lessThan(swMiss.elapsedMicroseconds));

      // LRU eviction throughput over 2,000 puts into capacity-50 cache
      final lru = LyricsLruCache(maxEntries: 50);
      final swLru = Stopwatch()..start();
      for (var i = 0; i < 2000; i++) {
        lru.put(LyricsLruCache.buildKey(trackId: 't-$i'), _makeLyrics('t-$i'));
      }
      swLru.stop();
      expect(lru.length, 50);
      expect(lru.metrics.evictions, 1950);

      // O(log n) sync lookup over 200-line song x 1,000 queries
      final lines = List<LyricsLineModel>.generate(
        200,
        (i) => LyricsLineModel(
          startTimeMs: (i + 1) * 1500,
          endTimeMs: (i + 1) * 1500 + 1400,
          text: 'Line $i',
        ),
      );
      const syncService = LyricsSyncService();
      final index = syncService.buildIndex(lines);
      final swSync = Stopwatch()..start();
      for (var q = 0; q < 1000; q++) {
        syncService.evaluate(
          index: index,
          position: Duration(milliseconds: ((q % 200) + 1) * 1500 + 200),
          isSynchronized: true,
        );
      }
      swSync.stop();

      debugPrint(
        'STAGE_10_8_BENCHMARK '
        'cache_miss_us=${swMiss.elapsedMicroseconds} '
        'cache_hit_us=${swHit.elapsedMicroseconds} '
        'lru_2000_puts_us=${swLru.elapsedMicroseconds} '
        'sync_1000_lookups_200lines_us=${swSync.elapsedMicroseconds}',
      );
    });
  });
}
