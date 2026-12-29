import 'dart:math';

import '../../../shared/exceptions/api_exception.dart';
import '../models/lyrics_record_model.dart';
import '../repositories/lyrics_repository.dart';
import 'python_lyrics_gateway.dart';

/// Business logic for Cadence AI synchronized lyrics retrieval, personal
/// user version persistence (SRS FR-LYR-01..11, BR-001), and Phase 5 Stage 2
/// Python Lyrics Service identification & retrieval.
class LyricsService {
  LyricsService(
    this._repository, {
    this._pythonLyricsGateway,
    LyricsVariantPersistenceRepository? variantRepository,
  }) : _variantRepository =
           variantRepository ??
           (_repository is LyricsVariantPersistenceRepository
               ? _repository as LyricsVariantPersistenceRepository
               : null);

  final LyricsRepository _repository;
  final LyricsVariantPersistenceRepository? _variantRepository;
  final PythonLyricsGateway? _pythonLyricsGateway;
  final Random _random = Random.secure();

  /// In-flight deduplication map keyed by `variantKey` so concurrent requests
  /// for the same track + display language share a single Groq generation call.
  final Map<String, Future<Map<String, dynamic>>> _inFlightGenerations =
      <String, Future<Map<String, dynamic>>>{};

  /// In-flight deduplication map for Stage 10.5 concurrent translation requests.
  final Map<String, Future<Map<String, dynamic>>> _inFlightTranslations =
      <String, Future<Map<String, dynamic>>>{};

  static const Set<String> _supportedTranslationLanguages = <String>{
    'en',
    'ur',
    'roman_ur',
    'hi',
    'pa',
    'ps',
    'ar',
    'es',
    'fr',
    'de',
    'tr',
    'pt',
  };

  static const Set<String> _eligibleTranslationSources = <String>{
    'ai_generated',
    'user_created',
    'user_supplied',
    'personal_edit',
    'authorized_original',
  };

  static const Set<String> _validModes = <String>{
    'source',
    'roman',
    'translation',
  };

  /// Fetches the active lyrics payload for [trackId].
  ///
  /// When [userId] is authenticated and has saved a personal version, that
  /// personal version is preferred; otherwise checks Stage 10.4 persistent
  /// display-language variants (when [displayLanguage] is provided) and falls
  /// back to canonical public lyrics (`ownerId == null`). Throws
  /// [NotFoundException] when no lyrics exist for [trackId].
  Future<Map<String, dynamic>> getTrackLyrics({
    required String trackId,
    String? userId,
    String? mode,
    String? displayLanguage,
    String? trackFingerprint,
  }) async {
    final normalizedTrackId = trackId.trim();
    if (normalizedTrackId.isEmpty) {
      throw const BadRequestException('Track ID is required.');
    }

    final normalizedMode = mode?.trim().toLowerCase();
    if (normalizedMode != null &&
        normalizedMode.isNotEmpty &&
        !_validModes.contains(normalizedMode)) {
      throw const BadRequestException(
        'Invalid lyrics mode. Expected one of: source, roman, translation.',
      );
    }

    LyricsRecord? record;
    if (userId != null && userId.isNotEmpty) {
      record = await _repository.findUserLyrics(
        trackId: normalizedTrackId,
        userId: userId,
      );
    }

    final normalizedDisplayLang = _normalizeLanguageCode(displayLanguage);
    final variantRepo = _variantRepository;
    if (record == null &&
        variantRepo != null &&
        normalizedDisplayLang != null &&
        normalizedDisplayLang.isNotEmpty) {
      record = await variantRepo.findPersistentVariant(
        trackId: normalizedTrackId,
        trackFingerprint: trackFingerprint,
        displayLanguage: normalizedDisplayLang,
      );
    }

    if (record == null) {
      final canonical = await _repository.findCanonicalLyrics(
        normalizedTrackId,
      );
      if (canonical != null &&
          (normalizedDisplayLang == null ||
              normalizedDisplayLang.isEmpty ||
              _normalizeLanguageCode(canonical.effectiveDisplayLanguage) ==
                  normalizedDisplayLang)) {
        record = canonical;
      }
    }

    if (record == null) {
      throw const NotFoundException(
        'No lyrics are currently available for this track.',
      );
    }

    return record.toApiJson(
      requestedMode: normalizedMode,
      fromPersistentStorage: true,
    );
  }

  /// Lists all saved shared display-language variants (`ownerId == null`) for
  /// [trackId] (or [trackFingerprint]). Never exposes private user lyrics.
  Future<Map<String, dynamic>> listTrackVariants({
    required String trackId,
    String? trackFingerprint,
  }) async {
    final normalizedTrackId = trackId.trim();
    if (normalizedTrackId.isEmpty) {
      throw const BadRequestException('Track ID is required.');
    }
    final variantRepo = _variantRepository;
    if (variantRepo == null) {
      return <String, dynamic>{
        'trackId': normalizedTrackId,
        'variants': const <Map<String, dynamic>>[],
      };
    }
    final variants = await variantRepo.listTrackVariants(
      trackId: normalizedTrackId,
      trackFingerprint: trackFingerprint,
    );
    return <String, dynamic>{
      'trackId': normalizedTrackId,
      'variants': variants
          .where((v) => !v.isPersonalVersion)
          .map((v) => v.toApiJson(fromPersistentStorage: true))
          .toList(growable: false),
    };
  }

  /// Forwards song metadata to the independent Python Lyrics Service for
  /// identification and authorized lyrics retrieval (Phase 5, Stage 2).
  ///
  /// Does not persist third-party lyrics into MongoDB.
  Future<Map<String, dynamic>> identifyLyrics({
    required Map<String, dynamic> body,
    String? requestId,
  }) async {
    final gateway = _pythonLyricsGateway;
    if (gateway == null || !gateway.isConfigured) {
      throw const ServiceUnavailableException(
        'The lyrics identification service is currently unavailable.',
        'lyrics_service_unavailable',
      );
    }

    final trackId = _readOptionalString(body['trackId'] ?? body['track_id']);
    if (trackId == null || trackId.isEmpty) {
      throw const BadRequestException('trackId is required.');
    }

    final songMap = body['song'] is Map<String, dynamic>
        ? body['song'] as Map<String, dynamic>
        : body;

    final title = _readOptionalString(songMap['title']) ?? '';
    final artist = _readOptionalString(
          songMap['artist'] ?? songMap['artistName'] ?? songMap['artist_name'],
        ) ??
        '';
    final album = _readOptionalString(
      songMap['album'] ?? songMap['albumTitle'] ?? songMap['album_title'],
    );
    final albumArtist = _readOptionalString(
      songMap['albumArtist'] ?? songMap['album_artist'],
    );
    final durationSeconds = _readOptionalDouble(
      songMap['durationSeconds'] ?? songMap['duration_seconds'],
    );
    final releaseYear = _readOptionalInt(
      songMap['releaseYear'] ?? songMap['release_year'],
    );
    final isrc = _readOptionalString(songMap['isrc']);
    final sourceId = _readOptionalString(
      songMap['sourceId'] ?? songMap['source_id'] ?? songMap['sourceTrackId'],
    );
    final sourceProvider = _readOptionalString(
      songMap['sourceProvider'] ?? songMap['source_provider'] ?? songMap['sourceType'],
    );
    final language = _readOptionalString(songMap['language']);
    final preferredLanguage = _readOptionalString(
      body['preferredLanguage'] ?? body['preferred_language'],
    );
    final preferredScript = _readOptionalString(
      body['preferredScript'] ?? body['preferred_script'],
    );

    final rawAudioMeta = songMap['audioMetadata'] ?? songMap['audio_metadata'];
    Map<String, Object?>? audioMetadata;
    if (rawAudioMeta is Map) {
      audioMetadata = <String, Object?>{};
      for (final entry in rawAudioMeta.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value;
        if (key.isNotEmpty &&
            (value == null || value is String || value is num || value is bool)) {
          audioMetadata[key] = value;
        }
      }
    }

    return gateway.identifyLyrics(
      PythonLyricsRequest(
        trackId: trackId,
        title: title,
        artist: artist,
        album: album,
        albumArtist: albumArtist,
        durationSeconds: durationSeconds,
        releaseYear: releaseYear,
        isrc: isrc,
        sourceId: sourceId,
        sourceProvider: sourceProvider,
        audioMetadata: audioMetadata,
        language: language,
        preferredLanguage: preferredLanguage,
        preferredScript: preferredScript,
        requestId: requestId,
      ),
    );
  }

  /// Generates or retrieves persisted AI original lyrics for a track and
  /// display language (Stage 10.4).
  ///
  /// Flow:
  /// 1. Resolve stable track identity + deterministic fingerprint + display language.
  /// 2. Check MongoDB for an existing valid variant -> return immediately (cache hit).
  /// 3. Deduplicate concurrent in-flight requests for the same (track, language).
  /// 4. Call Python/Groq generation gateway on cache miss.
  /// 5. Validate response and atomically upsert into MongoDB `lyrics` (`ownerId: null`).
  Future<Map<String, dynamic>> generateLyrics({
    required Map<String, dynamic> body,
    String? requestId,
  }) async {
    final rawTrackContext = body['trackContext'] ?? body['track_context'];
    final trackContext = _parseTrackContext(rawTrackContext);
    final autoAnalyze =
        (body['autoAnalyze'] ?? body['auto_analyze']) == true ||
        trackContext != null;

    final theme = _readOptionalString(body['theme']);
    if (!autoAnalyze &&
        (theme == null || theme.length < 3 || theme.length > 300)) {
      throw const BadRequestException(
        'theme is required and must be between 3 and 300 characters.',
        code: 'invalid_lyrics_generation_request',
      );
    }
    if (theme != null && theme.length > 300) {
      throw const BadRequestException(
        'theme must be at most 300 characters.',
        code: 'invalid_lyrics_generation_request',
      );
    }

    final rawStructure = body['structure'];
    List<String>? structure;
    if (rawStructure != null) {
      if (rawStructure is! List) {
        throw const BadRequestException(
          'structure must be an array of song section names.',
          code: 'invalid_lyrics_generation_request',
        );
      }
      structure = rawStructure
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false);
      if (structure.isEmpty || structure.length > 12) {
        throw const BadRequestException(
          'structure must contain between 1 and 12 song sections.',
          code: 'invalid_lyrics_generation_request',
        );
      }
    }

    final requestedSourceLang = _normalizeLanguageCode(
      _readOptionalString(body['sourceLanguage'] ?? body['source_language']),
    );
    final requestedDisplayLang = _normalizeLanguageCode(
      _readOptionalString(
        body['displayLanguage'] ??
            body['display_language'] ??
            body['language'] ??
            body['languageCode'] ??
            body['language_code'],
      ),
    );
    final generationType =
        _readOptionalString(
          body['generationType'] ?? body['generation_type'],
        ) ??
        'original';
    final forceRegenerate =
        (body['forceRegenerate'] ?? body['force_regenerate']) == true;

    final trackTitle =
        _readOptionalString(body['trackTitle'] ?? body['track_title']) ??
        _readOptionalString(trackContext?['title']) ??
        _readOptionalString(body['songTitle'] ?? body['song_title']);
    final artist =
        _readOptionalString(body['artist']) ??
        _readOptionalString(trackContext?['artist']);
    final album =
        _readOptionalString(body['album']) ??
        _readOptionalString(trackContext?['album']);
    final durationSeconds =
        _readOptionalDouble(
          body['durationSeconds'] ?? body['duration_seconds'],
        ) ??
        _readOptionalDouble(trackContext?['duration_seconds']);

    final rawTrackId =
        _readOptionalString(body['trackId'] ?? body['track_id']) ??
        _readOptionalString(trackContext?['track_id']);
    final trackFingerprint =
        _readOptionalString(
          body['trackFingerprint'] ?? body['track_fingerprint'],
        ) ??
        TrackIdentityHelper.computeFingerprint(
          title: trackTitle,
          artist: artist,
          album: album,
          durationSeconds: durationSeconds,
          sourceProvider: _readOptionalString(trackContext?['source_type']),
          sourceTrackId: TrackIdentityHelper.isStableTrackId(rawTrackId)
              ? rawTrackId
              : null,
        );
    final stableTrackId = TrackIdentityHelper.isStableTrackId(rawTrackId)
        ? rawTrackId!
        : (trackFingerprint ?? '');

    final lookupDisplayLang = requestedDisplayLang;
    final variantRepo = _variantRepository;

    // Step A & B: Persistent MongoDB lookup (cache hit skips Groq/Python completely).
    if (!forceRegenerate &&
        variantRepo != null &&
        stableTrackId.isNotEmpty &&
        lookupDisplayLang != null &&
        lookupDisplayLang.isNotEmpty) {
      final cachedRecord = await variantRepo.findPersistentVariant(
        trackId: stableTrackId,
        trackFingerprint: trackFingerprint,
        displayLanguage: lookupDisplayLang,
        lyricsType: generationType,
        lyricsSource: 'ai_generated',
      );
      if (cachedRecord != null &&
          cachedRecord.status == 'ready' &&
          (cachedRecord.sections.isNotEmpty ||
              (cachedRecord.lyricsText?.isNotEmpty ?? false) ||
              cachedRecord.lines.isNotEmpty)) {
        return cachedRecord.toGenerationApiJson(cached: true);
      }
    }

    final gateway = _pythonLyricsGateway;
    if (gateway == null || !gateway.isConfigured) {
      throw const ServiceUnavailableException(
        'The AI lyrics generation service is currently unavailable.',
        'lyrics_service_unavailable',
      );
    }

    final dedupKey = (stableTrackId.isNotEmpty && lookupDisplayLang != null)
        ? TrackIdentityHelper.buildVariantKey(
            trackIdentity: stableTrackId,
            displayLanguage: lookupDisplayLang,
            lyricsType: generationType,
            lyricsSource: 'ai_generated',
          )
        : null;

    // Step D: Deduplicate concurrent generation requests for the same track & language.
    if (!forceRegenerate && dedupKey != null) {
      final existingFlight = _inFlightGenerations[dedupKey];
      if (existingFlight != null) {
        return existingFlight;
      }
    }

    Future<Map<String, dynamic>> executeGeneration() async {
      final pythonResult = await gateway.generateLyrics(
        PythonLyricsGenerationRequest(
          theme: theme,
          genre: _readOptionalString(body['genre']),
          mood: _readOptionalString(body['mood']),
          songTitle: _readOptionalString(
            body['songTitle'] ?? body['song_title'],
          ),
          styleDescription: _readOptionalString(
            body['styleDescription'] ?? body['style_description'],
          ),
          structure: structure,
          length: _readOptionalString(body['length']),
          creativeInstructions: _readOptionalString(
            body['creativeInstructions'] ?? body['creative_instructions'],
          ),
          language:
              requestedDisplayLang ??
              _normalizeLanguageCode(
                _readOptionalString(
                  body['language'] ??
                      body['languageCode'] ??
                      body['language_code'],
                ),
              ),
          sourceLanguage: requestedSourceLang,
          displayLanguage:
              requestedDisplayLang ??
              _normalizeLanguageCode(
                _readOptionalString(
                  body['displayLanguage'] ?? body['display_language'],
                ),
              ),
          script: _readOptionalString(body['script']),
          generationType: generationType,
          trackTitle: trackTitle,
          artist: artist,
          durationSeconds: durationSeconds,
          trackContext: trackContext,
          autoAnalyze: autoAnalyze,
          requestId: requestId,
        ),
      );

      // Guard: Never silently accept or persist lyrics in the wrong language
      // (e.g., English output for a Roman Urdu request).
      if (pythonResult['status'] == 'generated' &&
          lookupDisplayLang != null &&
          lookupDisplayLang.isNotEmpty) {
        final returnedLang = _normalizeLanguageCode(
          _readOptionalString(
            pythonResult['display_language'] ??
                pythonResult['displayLanguage'] ??
                pythonResult['language_code'] ??
                pythonResult['languageCode'],
          ),
        );
        if (returnedLang != null && returnedLang != lookupDisplayLang) {
          return <String, dynamic>{
            ...pythonResult,
            'status': 'generation_failed',
            'lyrics': null,
            'sections': const <Map<String, dynamic>>[],
            'display_language': lookupDisplayLang,
            'language_code': lookupDisplayLang,
            'cached': false,
            'fromPersistentStorage': false,
            'message':
                'Generated lyrics language ($returnedLang) did not match requested language ($lookupDisplayLang). Please try again.',
          };
        }
      }

      // Step E: Persist ONLY validated, non-empty generated lyrics.
      if (variantRepo != null &&
          stableTrackId.isNotEmpty &&
          pythonResult['status'] == 'generated') {
        final record = _buildPersistentVariantRecord(
          trackId: stableTrackId,
          trackFingerprint: trackFingerprint,
          trackTitle: trackTitle,
          artist: artist,
          album: album,
          requestedSourceLanguage: requestedSourceLang,
          requestedDisplayLanguage: lookupDisplayLang,
          generationType: generationType,
          pythonResult: pythonResult,
        );
        if (record != null) {
          final saved = await variantRepo.upsertPersistentVariant(record);
          return <String, dynamic>{
            ...pythonResult,
            'lyricsId': saved.lyricsId,
            'trackId': saved.trackId,
            if (saved.trackFingerprint != null)
              'trackFingerprint': saved.trackFingerprint,
            'source_language': saved.effectiveSourceLanguage,
            'display_language': saved.effectiveDisplayLanguage,
            'lyrics_source': saved.effectiveLyricsSource,
            'lyrics_type': saved.effectiveLyricsType,
            'created_at': saved.createdAt.toUtc().toIso8601String(),
            'updated_at': saved.updatedAt.toUtc().toIso8601String(),
            'version': saved.versionNumber,
            'cached': false,
            'fromPersistentStorage': false,
          };
        }
      }

      return <String, dynamic>{
        ...pythonResult,
        'cached': false,
        'fromPersistentStorage': false,
      };
    }

    if (dedupKey == null) {
      return executeGeneration();
    }

    final future = executeGeneration();
    _inFlightGenerations[dedupKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightGenerations[dedupKey], future)) {
        _inFlightGenerations.remove(dedupKey);
      }
    }
  }

  LyricsRecord? _buildPersistentVariantRecord({
    required String trackId,
    required String? trackFingerprint,
    required String? trackTitle,
    required String? artist,
    required String? album,
    required String? requestedSourceLanguage,
    required String? requestedDisplayLanguage,
    required String generationType,
    required Map<String, dynamic> pythonResult,
  }) {
    final rawSections = pythonResult['sections'];
    final sections = <LyricsSectionRecord>[];
    if (rawSections is List) {
      for (final item in rawSections) {
        if (item is Map<String, dynamic>) {
          final sec = LyricsSectionRecord.fromMap(item);
          if (sec.isValid) sections.add(sec);
        }
      }
    }
    final rawLyrics = (pythonResult['lyrics'] as String?)?.trim() ?? '';
    if (sections.isEmpty && rawLyrics.isEmpty) {
      return null;
    }

    final flatLines = <LyricsLineRecord>[];
    if (sections.isNotEmpty) {
      for (final sec in sections) {
        flatLines.add(
          LyricsLineRecord(startTimeMs: 0, endTimeMs: 0, text: '[${sec.title}]'),
        );
        for (final line in sec.lines) {
          flatLines.add(
            LyricsLineRecord(startTimeMs: 0, endTimeMs: 0, text: line.text),
          );
        }
      }
    } else {
      for (final line in rawLyrics.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.isNotEmpty) {
          flatLines.add(
            LyricsLineRecord(startTimeMs: 0, endTimeMs: 0, text: trimmed),
          );
        }
      }
    }
    if (flatLines.isEmpty) return null;

    final displayLang =
        _readOptionalString(
          pythonResult['display_language'] ??
              pythonResult['language_code'] ??
              requestedDisplayLanguage,
        )?.toLowerCase() ??
        'en';
    final sourceLang =
        _readOptionalString(
          pythonResult['source_language'] ?? requestedSourceLanguage,
        )?.toLowerCase() ??
        displayLang;
    final lyricsType =
        _readOptionalString(pythonResult['lyrics_type']) ?? generationType;
    final now = DateTime.now().toUtc();
    final variantKey = TrackIdentityHelper.buildVariantKey(
      trackIdentity: trackId,
      displayLanguage: displayLang,
      lyricsType: lyricsType,
      lyricsSource: 'ai_generated',
    );
    final rawStructure = pythonResult['structure'] is List
        ? (pythonResult['structure'] as List)
              .whereType<String>()
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList(growable: false)
        : sections.map((s) => s.title).toList(growable: false);

    return LyricsRecord(
      lyricsId: _generateLyricsId(),
      trackId: trackId,
      ownerId: null,
      variantKey: variantKey,
      trackFingerprint: trackFingerprint,
      trackTitle:
          _readOptionalString(pythonResult['title']) ?? trackTitle,
      artist: artist,
      album: album,
      language: displayLang,
      sourceLanguage: sourceLang,
      displayLanguage: displayLang,
      outputMode: 'source',
      isSynchronized: false,
      isAiGenerated: true,
      sourceLabel: 'Cadence AI Original',
      lyricsSource: 'ai_generated',
      lyricsType: lyricsType,
      generationProvider: _readOptionalString(pythonResult['provider']) ?? 'groq',
      generationModel: _readOptionalString(pythonResult['model']),
      genre: _readOptionalString(pythonResult['genre']),
      mood: _readOptionalString(pythonResult['mood']),
      script: _readOptionalString(pythonResult['script']),
      textDirection: _readOptionalString(pythonResult['text_direction']),
      nativeLanguageName: _readOptionalString(
        pythonResult['native_language_name'],
      ),
      languageName: _readOptionalString(pythonResult['language']),
      sections: List<LyricsSectionRecord>.unmodifiable(sections),
      lyricsText: rawLyrics.isNotEmpty ? rawLyrics : null,
      structure: rawStructure,
      status: 'ready',
      lines: List<LyricsLineRecord>.unmodifiable(flatLines),
      versionNumber: 1,
      createdAt: now,
      updatedAt: now,
    );
  }

  static String? _normalizeLanguageCode(String? raw) {
    final trimmed = raw?.trim().toLowerCase();
    if (trimmed == null || trimmed.isEmpty) return null;
    const aliases = <String, String>{
      'roman-ur': 'roman_ur',
      'roman_urdu': 'roman_ur',
      'romanurdu': 'roman_ur',
      'roman urdu': 'roman_ur',
      'eng': 'en',
      'english': 'en',
      'urd': 'ur',
      'urdu': 'ur',
      'hin': 'hi',
      'hindi': 'hi',
      'pan': 'pa',
      'punjabi': 'pa',
      'pus': 'ps',
      'pbt': 'ps',
      'pashto': 'ps',
      'pakhto': 'ps',
      'ara': 'ar',
      'arabic': 'ar',
      'spa': 'es',
      'spanish': 'es',
      'fra': 'fr',
      'fre': 'fr',
      'french': 'fr',
      'deu': 'de',
      'ger': 'de',
      'german': 'de',
      'tur': 'tr',
      'turkish': 'tr',
      'por': 'pt',
      'portuguese': 'pt',
    };
    return aliases[trimmed] ?? trimmed;
  }

  static Map<String, Object?>? _parseTrackContext(Object? raw) {
    if (raw is! Map) return null;
    final map = <String, Object?>{};
    void putStr(String targetKey, List<String> sourceKeys) {
      for (final key in sourceKeys) {
        final v = _readOptionalString(raw[key]);
        if (v != null) {
          map[targetKey] = v;
          return;
        }
      }
    }

    putStr('track_id', const <String>['trackId', 'track_id']);
    putStr('title', const <String>['title']);
    putStr('artist', const <String>['artist', 'artistName', 'artist_name']);
    putStr('album', const <String>['album', 'albumTitle', 'album_title']);
    putStr('genre', const <String>['genre']);
    putStr('language', const <String>['language']);
    putStr('source_type', const <String>['sourceType', 'source_type']);
    putStr('mood_hint', const <String>['moodHint', 'mood_hint']);

    final durationSeconds = _readOptionalDouble(
      raw['durationSeconds'] ?? raw['duration_seconds'],
    );
    if (durationSeconds != null) map['duration_seconds'] = durationSeconds;

    final releaseYear = _readOptionalInt(
      raw['releaseYear'] ?? raw['release_year'],
    );
    if (releaseYear != null) map['release_year'] = releaseYear;

    final tempoBpm = _readOptionalDouble(raw['tempoBpm'] ?? raw['tempo_bpm']);
    if (tempoBpm != null) map['tempo_bpm'] = tempoBpm;

    final rawEnergy = raw['energy'];
    if (rawEnergy is num) {
      final clamped = rawEnergy.toDouble().clamp(0.0, 1.0);
      map['energy'] = clamped;
    }

    final rawFeatures = raw['audioFeatures'] ?? raw['audio_features'];
    if (rawFeatures is Map) {
      final features = <String, Object?>{};
      for (final entry in rawFeatures.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value;
        if (key.isNotEmpty &&
            (value == null || value is String || value is num || value is bool)) {
          features[key] = value;
        }
      }
      if (features.isNotEmpty) {
        map['audio_features'] = features;
      }
    }

    return map.isEmpty ? null : map;
  }

  /// Stage 10.5: Translates an eligible lyrics variant into [targetLanguage],
  /// preserving musical section/line structure and persisting each translated
  /// variant independently in MongoDB without modifying the original.
  Future<Map<String, dynamic>> translateLyrics({
    required Map<String, dynamic> body,
    required String userId,
    String? requestId,
  }) async {
    final targetLanguage = _readOptionalString(
      body['targetLanguage'] ?? body['target_language'],
    )?.toLowerCase();
    if (targetLanguage == null ||
        !_supportedTranslationLanguages.contains(targetLanguage)) {
      throw const BadRequestException(
        'targetLanguage is required and must be a supported language code.',
        code: 'invalid_lyrics_translation_request',
      );
    }

    final script = _readOptionalString(body['script']);
    final sourceVariantId = _readOptionalString(
      body['sourceVariantId'] ?? body['source_variant_id'],
    );
    final rawTrackId = _readOptionalString(body['trackId'] ?? body['track_id']);
    final trackFingerprint = _readOptionalString(
      body['trackFingerprint'] ?? body['track_fingerprint'],
    );
    final requestedSourceLang = _readOptionalString(
      body['sourceLanguage'] ?? body['source_language'],
    )?.toLowerCase();

    // Step A: Resolve source lyrics record (preferring explicit sourceVariantId).
    LyricsRecord? sourceRecord;
    if (sourceVariantId != null) {
      sourceRecord = await _repository.findByLyricsId(sourceVariantId);
      if (sourceRecord == null) {
        throw const NotFoundException('Source lyrics variant was not found.');
      }
      // Enforce strict privacy: never allow translating another user's private lyrics.
      if (sourceRecord.isPersonalVersion && sourceRecord.ownerId != userId) {
        throw const ForbiddenException(
          'You do not have permission to access this private lyrics version.',
        );
      }
    } else if (rawTrackId != null) {
      final variantRepo = _variantRepository;
      if (variantRepo != null && requestedSourceLang != null) {
        sourceRecord = await variantRepo.findPersistentVariant(
          trackId: rawTrackId,
          trackFingerprint: trackFingerprint,
          displayLanguage: requestedSourceLang,
        );
      }
      sourceRecord ??= await _repository.findUserLyrics(
        trackId: rawTrackId,
        userId: userId,
      );
      sourceRecord ??= await _repository.findCanonicalLyrics(rawTrackId);
    }

    // Build source sections either from resolved DB record or explicitly supplied user sections.
    List<Map<String, Object?>> sourceSections = const <Map<String, Object?>>[];
    String effectiveSourceLang;
    String currentDisplayLang;
    String effectiveLyricsSource;
    String effectiveLyricsType;
    String effectiveTrackId;
    String? effectiveFingerprint;
    String? effectiveTitle;
    String? effectiveSourceVariantId;

    if (sourceRecord != null) {
      effectiveTrackId = sourceRecord.trackId;
      effectiveFingerprint = sourceRecord.trackFingerprint ?? trackFingerprint;
      effectiveSourceLang = sourceRecord.effectiveSourceLanguage;
      currentDisplayLang = sourceRecord.effectiveDisplayLanguage;
      effectiveLyricsSource = sourceRecord.effectiveLyricsSource;
      effectiveLyricsType = sourceRecord.effectiveLyricsType;
      effectiveTitle = sourceRecord.trackTitle;
      effectiveSourceVariantId = sourceRecord.lyricsId;

      // Step B: Copyright & licensing eligibility enforcement.
      final isEligible =
          sourceRecord.isAiGenerated ||
          sourceRecord.isPersonalVersion ||
          _eligibleTranslationSources.contains(
            effectiveLyricsSource.toLowerCase(),
          );
      if (!isEligible) {
        throw const ForbiddenException(
          'This lyrics source is not eligible for automated translation under copyright rules.',
        );
      }

      sourceSections = _extractSectionsFromRecord(sourceRecord);
    } else {
      // Allow translating explicitly user-supplied sections only when marked eligible.
      final rawSections = body['sections'];
      final suppliedSource =
          _readOptionalString(body['lyricsSource'] ?? body['lyrics_source'])
              ?.toLowerCase() ??
          '';
      if (rawSections is! List || rawSections.isEmpty) {
        throw const NotFoundException(
          'No eligible source lyrics were found for translation.',
        );
      }
      if (!_eligibleTranslationSources.contains(suppliedSource)) {
        throw const ForbiddenException(
          'This lyrics source is not eligible for automated translation under copyright rules.',
        );
      }
      if (requestedSourceLang == null ||
          !_supportedTranslationLanguages.contains(requestedSourceLang)) {
        throw const BadRequestException(
          'sourceLanguage is required and must be a supported language code.',
          code: 'invalid_lyrics_translation_request',
        );
      }
      final parsedSuppliedSections = rawSections
          .whereType<Map<String, dynamic>>()
          .map((m) => LyricsSectionRecord.fromMap(m))
          .where((s) => s.isValid)
          .toList(growable: false);
      _validateSuppliedSectionTimestamps(parsedSuppliedSections);
      sourceSections = parsedSuppliedSections
          .map((s) => s.toDocument())
          .toList(growable: false);
      effectiveTrackId = rawTrackId ?? trackFingerprint ?? '';
      effectiveFingerprint = trackFingerprint;
      effectiveSourceLang = requestedSourceLang;
      currentDisplayLang = requestedSourceLang;
      effectiveLyricsSource = suppliedSource;
      effectiveLyricsType =
          _readOptionalString(body['lyricsType'] ?? body['lyrics_type']) ??
          'original';
      effectiveTitle = _readOptionalString(body['title']);
      effectiveSourceVariantId = sourceVariantId;
    }

    if (sourceSections.isEmpty) {
      throw const BadRequestException(
        'Source lyrics contain no translatable sections.',
        code: 'invalid_lyrics_translation_request',
      );
    }
    if (currentDisplayLang == targetLanguage && targetLanguage != 'pa') {
      throw const BadRequestException(
        'Target language must differ from the current lyrics language.',
        code: 'invalid_lyrics_translation_request',
      );
    }

    final variantRepo = _variantRepository;
    final canShareInDb =
        variantRepo != null &&
        effectiveTrackId.isNotEmpty &&
        (sourceRecord == null || !sourceRecord.isPersonalVersion);

    // Step C: Persistent translation cache hit -> zero Python/Groq calls!
    if (canShareInDb) {
      final cached = await variantRepo.findPersistentVariant(
        trackId: effectiveTrackId,
        trackFingerprint: effectiveFingerprint,
        displayLanguage: targetLanguage,
        lyricsType: 'translation',
        lyricsSource: 'ai_translation',
      );
      if (cached != null &&
          cached.status == 'ready' &&
          cached.sections.isNotEmpty) {
        return cached.toTranslationApiJson(cached: true);
      }
    }

    final gateway = _pythonLyricsGateway;
    if (gateway == null || !gateway.isConfigured) {
      throw const ServiceUnavailableException(
        'The AI lyrics translation service is currently unavailable.',
        'lyrics_service_unavailable',
      );
    }

    final dedupKey = canShareInDb
        ? TrackIdentityHelper.buildVariantKey(
            trackIdentity: effectiveTrackId,
            displayLanguage: targetLanguage,
            lyricsType: 'translation',
            lyricsSource: 'ai_translation',
          )
        : null;

    if (dedupKey != null) {
      final inFlight = _inFlightTranslations[dedupKey];
      if (inFlight != null) return inFlight;
    }

    Future<Map<String, dynamic>> executeTranslation() async {
      final pythonResult = await gateway.translateLyrics(
        PythonLyricsTranslationRequest(
          trackId: effectiveTrackId.isNotEmpty ? effectiveTrackId : null,
          trackFingerprint: effectiveFingerprint,
          sourceVariantId: effectiveSourceVariantId,
          title: effectiveTitle,
          sourceLanguage: currentDisplayLang,
          targetLanguage: targetLanguage,
          script: script,
          sections: sourceSections,
          lyricsType: effectiveLyricsType,
          lyricsSource: effectiveLyricsSource,
          requestId: requestId,
        ),
      );

      // Step D & E: Persist ONLY valid translated variants, never overwriting original.
      if (canShareInDb && pythonResult['status'] == 'translated') {
        final record = _buildTranslatedVariantRecord(
          trackId: effectiveTrackId,
          trackFingerprint: effectiveFingerprint,
          sourceRecord: sourceRecord,
          sourceLanguage: effectiveSourceLang,
          targetLanguage: targetLanguage,
          sourceVariantId: effectiveSourceVariantId,
          pythonResult: pythonResult,
        );
        if (record != null) {
          final saved = await variantRepo.upsertPersistentVariant(record);
          return saved.toTranslationApiJson(cached: false);
        }
      }

      return <String, dynamic>{
        ...pythonResult,
        'cached': false,
        'fromPersistentStorage': false,
      };
    }

    if (dedupKey == null) {
      return executeTranslation();
    }

    final future = executeTranslation();
    _inFlightTranslations[dedupKey] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlightTranslations[dedupKey], future)) {
        _inFlightTranslations.remove(dedupKey);
      }
    }
  }

  List<Map<String, Object?>> _extractSectionsFromRecord(LyricsRecord record) {
    final headerRe = RegExp(r'^\[([^\[\]]{1,48})\]$');

    if (record.sections.isNotEmpty) {
      final hasSectionTimestamps = record.sections.any(
        (sec) => sec.lines.any((l) => l.hasTimestamp),
      );
      if (hasSectionTimestamps || record.lines.isEmpty) {
        return record.sections
            .map((s) => s.toDocument())
            .toList(growable: false);
      }

      // Enrich section lines from timed record.lines when available (Stage 10.6).
      final timedContentLines = record.lines
          .where((l) {
            final t = l.text.trim();
            return t.isNotEmpty && !headerRe.hasMatch(t);
          })
          .toList(growable: false);
      final totalSectionLines = record.sections.fold<int>(
        0,
        (sum, s) => sum + s.lines.length,
      );
      if (timedContentLines.length == totalSectionLines &&
          timedContentLines.any((l) => l.startTimeMs > 0 || l.endTimeMs > 0)) {
        var cursor = 0;
        final enriched = <Map<String, Object?>>[];
        for (final sec in record.sections) {
          final enrichedLines = <LyricsSectionLineRecord>[];
          for (final line in sec.lines) {
            final timed = timedContentLines[cursor++];
            final validTiming =
                timed.startTimeMs >= 0 &&
                timed.endTimeMs >= 0 &&
                (timed.endTimeMs == 0 || timed.endTimeMs >= timed.startTimeMs) &&
                (timed.startTimeMs > 0 || timed.endTimeMs > 0);
            enrichedLines.add(
              LyricsSectionLineRecord(
                text: line.text,
                startTimeMs: validTiming ? timed.startTimeMs : null,
                endTimeMs: validTiming ? timed.endTimeMs : null,
                timestampSource: validTiming ? 'original' : null,
              ),
            );
          }
          enriched.add(
            LyricsSectionRecord(
              sectionType: sec.sectionType,
              title: sec.title,
              lines: List<LyricsSectionLineRecord>.unmodifiable(enrichedLines),
            ).toDocument(),
          );
        }
        return enriched;
      }

      return record.sections
          .map((s) => s.toDocument())
          .toList(growable: false);
    }

    final built = <LyricsSectionRecord>[];
    var currentTitle = 'Verse 1';
    var currentLines = <LyricsSectionLineRecord>[];

    void flush() {
      if (currentLines.isNotEmpty) {
        built.add(
          LyricsSectionRecord(
            sectionType: currentTitle.toLowerCase().contains('chorus')
                ? 'chorus'
                : (currentTitle.toLowerCase().contains('bridge')
                      ? 'bridge'
                      : 'verse'),
            title: currentTitle,
            lines: List<LyricsSectionLineRecord>.unmodifiable(currentLines),
          ),
        );
      }
    }

    for (final line in record.lines) {
      final text = line.text.trim();
      if (text.isEmpty) continue;
      final match = headerRe.firstMatch(text);
      if (match != null) {
        flush();
        currentTitle = match.group(1)!.trim();
        currentLines = <LyricsSectionLineRecord>[];
      } else {
        final validTiming =
            line.startTimeMs >= 0 &&
            line.endTimeMs >= 0 &&
            (line.endTimeMs == 0 || line.endTimeMs >= line.startTimeMs) &&
            (line.startTimeMs > 0 || line.endTimeMs > 0);
        currentLines.add(
          LyricsSectionLineRecord(
            text: text,
            startTimeMs: validTiming ? line.startTimeMs : null,
            endTimeMs: validTiming ? line.endTimeMs : null,
            timestampSource: validTiming ? 'original' : null,
          ),
        );
      }
    }
    flush();
    return built.map((s) => s.toDocument()).toList(growable: false);
  }

  static void _validateSuppliedSectionTimestamps(
    List<LyricsSectionRecord> sections,
  ) {
    var prevStart = -1;
    for (final sec in sections) {
      for (final line in sec.lines) {
        final start = line.startTimeMs;
        final end = line.endTimeMs;
        if (start != null && start < 0) {
          throw const BadRequestException(
            'Timestamps cannot be negative.',
            code: 'invalid_lyrics_timestamps',
          );
        }
        if (end != null && end < 0) {
          throw const BadRequestException(
            'Timestamps cannot be negative.',
            code: 'invalid_lyrics_timestamps',
          );
        }
        if (start != null && end != null && end > 0 && end < start) {
          throw const BadRequestException(
            'Line end_time_ms cannot be earlier than start_time_ms.',
            code: 'invalid_lyrics_timestamps',
          );
        }
        if (start != null && (start > 0 || (end ?? 0) > 0)) {
          if (prevStart >= 0 && start < prevStart) {
            throw const BadRequestException(
              'Timestamps must be in non-decreasing order.',
              code: 'invalid_lyrics_timestamps',
            );
          }
          prevStart = start;
        }
      }
    }
  }

  LyricsRecord? _buildTranslatedVariantRecord({
    required String trackId,
    required String? trackFingerprint,
    required LyricsRecord? sourceRecord,
    required String sourceLanguage,
    required String targetLanguage,
    required String? sourceVariantId,
    required Map<String, dynamic> pythonResult,
  }) {
    final rawSections = pythonResult['sections'];
    final sections = <LyricsSectionRecord>[];
    if (rawSections is List) {
      for (final item in rawSections) {
        if (item is Map<String, dynamic>) {
          final sec = LyricsSectionRecord.fromMap(item);
          if (sec.isValid) sections.add(sec);
        }
      }
    }
    if (sections.isEmpty) return null;

    // Validate estimated timestamps from Python before persisting (Stage 10.6).
    var validTimedLines = 0;
    var hasInvalidTiming = false;
    var prevStart = -1;
    for (final sec in sections) {
      for (final line in sec.lines) {
        final start = line.startTimeMs;
        final end = line.endTimeMs;
        if (start == null && end == null) continue;
        final s = start ?? 0;
        final e = end ?? 0;
        if (s < 0 || e < 0 || (e > 0 && e < s)) {
          hasInvalidTiming = true;
          break;
        }
        if (s > 0 || e > 0) {
          if (prevStart >= 0 && s < prevStart) {
            hasInvalidTiming = true;
            break;
          }
          prevStart = s;
          validTimedLines++;
        }
      }
      if (hasInvalidTiming) break;
    }

    final useEstimatedTiming = !hasInvalidTiming && validTimedLines > 0;
    final timingStatus = useEstimatedTiming
        ? (_readOptionalString(pythonResult['timing_status']) ??
              'estimated_from_original')
        : 'unavailable';
    final timestampProvenance = useEstimatedTiming
        ? (_readOptionalString(pythonResult['timestamp_provenance']) ??
              'estimated_from_original')
        : 'unavailable';

    final sanitizedSections = useEstimatedTiming
        ? sections
        : sections
              .map(
                (sec) => LyricsSectionRecord(
                  sectionType: sec.sectionType,
                  title: sec.title,
                  lines: sec.lines
                      .map(
                        (l) => LyricsSectionLineRecord(
                          text: l.text,
                          timestampSource: 'unavailable',
                        ),
                      )
                      .toList(growable: false),
                ),
              )
              .toList(growable: false);

    final flatLines = <LyricsLineRecord>[];
    for (final sec in sanitizedSections) {
      flatLines.add(
        LyricsLineRecord(startTimeMs: 0, endTimeMs: 0, text: '[${sec.title}]'),
      );
      for (final line in sec.lines) {
        final lineStart = useEstimatedTiming ? (line.startTimeMs ?? 0) : 0;
        final lineEnd = useEstimatedTiming ? (line.endTimeMs ?? 0) : 0;
        flatLines.add(
          LyricsLineRecord(
            startTimeMs: lineStart,
            endTimeMs: lineEnd,
            text: line.text,
            timestampSource: useEstimatedTiming
                ? (line.timestampSource ?? 'estimated_from_original')
                : 'unavailable',
          ),
        );
      }
    }

    final now = DateTime.now().toUtc();
    final variantKey = TrackIdentityHelper.buildVariantKey(
      trackIdentity: trackId,
      displayLanguage: targetLanguage,
      lyricsType: 'translation',
      lyricsSource: 'ai_translation',
    );
    final rawLyrics = (pythonResult['lyrics'] as String?)?.trim();
    final rawStructure = sanitizedSections
        .map((s) => s.title)
        .toList(growable: false);

    return LyricsRecord(
      lyricsId: _generateLyricsId(),
      trackId: trackId,
      ownerId: null,
      variantKey: variantKey,
      trackFingerprint: trackFingerprint,
      trackTitle:
          _readOptionalString(pythonResult['title']) ??
          sourceRecord?.trackTitle,
      artist: sourceRecord?.artist,
      album: sourceRecord?.album,
      timingStatus: timingStatus,
      timestampProvenance: timestampProvenance,
      language: targetLanguage,
      sourceLanguage: sourceLanguage,
      displayLanguage: targetLanguage,
      outputMode: 'source',
      isSynchronized: useEstimatedTiming,
      isAiGenerated: true,
      sourceLabel: 'Cadence AI Translation',
      lyricsSource: 'ai_translation',
      lyricsType: 'translation',
      generationProvider: _readOptionalString(pythonResult['provider']) ?? 'groq',
      generationModel: _readOptionalString(pythonResult['model']),
      genre: sourceRecord?.genre,
      mood: sourceRecord?.mood,
      script: _readOptionalString(pythonResult['script']),
      textDirection: _readOptionalString(pythonResult['text_direction']),
      nativeLanguageName: _readOptionalString(
        pythonResult['native_language_name'],
      ),
      languageName: _readOptionalString(pythonResult['language']),
      sections: List<LyricsSectionRecord>.unmodifiable(sanitizedSections),
      lyricsText: rawLyrics?.isNotEmpty == true ? rawLyrics : null,
      structure: rawStructure,
      status: 'ready',
      isTranslation: true,
      translationOf: sourceVariantId,
      translatedAt: now,
      lines: List<LyricsLineRecord>.unmodifiable(flatLines),
      versionNumber: 1,
      createdAt: now,
      updatedAt: now,
    );
  }

  /// Forwards Urdu ↔ Roman Urdu transliteration requests to the independent
  /// Python Lyrics Service (`POST /internal/v1/lyrics/transliterate`).
  ///
  /// Preserves UTF-8 Unicode and does not persist transliterated lyrics.
  Future<Map<String, dynamic>> transliterateLyrics({
    required Map<String, dynamic> body,
    String? requestId,
  }) async {
    final gateway = _pythonLyricsGateway;
    if (gateway == null || !gateway.isConfigured) {
      throw const ServiceUnavailableException(
        'The lyrics transliteration service is currently unavailable.',
        'lyrics_service_unavailable',
      );
    }

    final rawText = body['text'];
    if (rawText is! String || rawText.trim().isEmpty) {
      throw const BadRequestException(
        'text is required and cannot be empty.',
        code: 'invalid_transliteration_request',
      );
    }
    if (rawText.length > 20000) {
      throw const BadRequestException(
        'text exceeds the maximum allowed length of 20000 characters.',
        code: 'invalid_transliteration_request',
      );
    }

    return gateway.transliterateLyrics(
      PythonTransliterationRequest(
        text: rawText,
        sourceLanguage:
            _readOptionalString(
              body['sourceLanguage'] ?? body['source_language'],
            ) ??
            'ur',
        sourceScript:
            _readOptionalString(
              body['sourceScript'] ?? body['source_script'],
            ) ??
            'Urdu',
        targetScript:
            _readOptionalString(
              body['targetScript'] ?? body['target_script'],
            ) ??
            'Roman Urdu',
        romanization:
            _readOptionalString(body['romanization']) ?? 'cadence_standard',
        requestId: requestId,
      ),
    );
  }

  static String? _readOptionalString(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static double? _readOptionalDouble(Object? raw) {
    if (raw is num) {
      final value = raw.toDouble();
      return value > 0 ? value : null;
    }
    if (raw is String) {
      final parsed = double.tryParse(raw.trim());
      return parsed != null && parsed > 0 ? parsed : null;
    }
    return null;
  }

  static int? _readOptionalInt(Object? raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
    return null;
  }

  /// Saves a new personal edited lyrics version owned by [userId] without
  /// overwriting canonical track lyrics.
  Future<Map<String, dynamic>> savePersonalVersion({
    required String trackId,
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final normalizedTrackId = trackId.trim();
    if (normalizedTrackId.isEmpty) {
      throw const BadRequestException('Track ID is required.');
    }

    final parsedLines = _parseAndValidateLines(body['lines']);

    final existingVersions = await _repository.listUserVersions(
      trackId: normalizedTrackId,
      userId: userId,
    );
    final nextVersion = existingVersions.isEmpty
        ? 1
        : existingVersions.first.versionNumber + 1;

    final language = (body['language'] as String? ?? 'en').trim().toLowerCase();
    final outputMode = (body['outputMode'] as String? ?? 'source')
        .trim()
        .toLowerCase();
    if (!_validModes.contains(outputMode)) {
      throw const BadRequestException(
        'Invalid outputMode. Expected source, roman, or translation.',
      );
    }
    final isSynchronized =
        body['isSynchronized'] as bool? ??
        parsedLines.any((l) => l.startTimeMs > 0 || l.endTimeMs > 0);
    final now = DateTime.now().toUtc();

    final rawVersionName = (body['versionName'] as String?)?.trim();
    if (rawVersionName != null &&
        rawVersionName.isNotEmpty &&
        (rawVersionName.length < 2 || rawVersionName.length > 80)) {
      throw const BadRequestException(
        'versionName must be between 2 and 80 characters.',
      );
    }
    final parentVersionId = (body['parentVersionId'] as String?)?.trim();
    final timingStatus = !isSynchronized
        ? 'static'
        : (parsedLines.any((l) => l.timingStale) ? 'stale' : 'synced');

    final record = LyricsRecord(
      lyricsId: _generateLyricsId(),
      trackId: normalizedTrackId,
      ownerId: userId,
      versionName: (rawVersionName != null && rawVersionName.isNotEmpty)
          ? rawVersionName
          : 'Personal Edit v$nextVersion',
      parentVersionId: (parentVersionId != null && parentVersionId.isNotEmpty)
          ? parentVersionId
          : null,
      timingStatus: timingStatus,
      language: language.isEmpty ? 'en' : language,
      outputMode: outputMode,
      isSynchronized: isSynchronized,
      isAiGenerated: body['isAiGenerated'] as bool? ?? false,
      sourceLabel: (body['sourceLabel'] as String?)?.trim().isNotEmpty == true
          ? (body['sourceLabel'] as String).trim()
          : 'Personal Edit',
      translationLanguage: (body['translationLanguage'] as String?)?.trim(),
      narrativeSummary: (body['narrativeSummary'] as String?)?.trim(),
      lines: parsedLines,
      versionNumber: nextVersion,
      createdAt: now,
      updatedAt: now,
    );

    final saved = await _repository.saveLyricsVersion(record);
    return saved.toApiJson();
  }

  /// Updates an existing user-owned personal lyrics version in place
  /// (`PUT /api/v1/lyrics/tracks/<trackId>/versions/<lyricsId>`).
  ///
  /// Protected canonical lyrics (`ownerId == null`) and other users' versions
  /// are strictly rejected with HTTP 403 Forbidden (SRS §6.3, BR-009, BR-001).
  Future<Map<String, dynamic>> updatePersonalVersion({
    required String trackId,
    required String lyricsId,
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    final normalizedTrackId = trackId.trim();
    final normalizedLyricsId = lyricsId.trim();
    if (normalizedTrackId.isEmpty || normalizedLyricsId.isEmpty) {
      throw const BadRequestException('Track ID and lyrics ID are required.');
    }

    final existing = await _repository.findByLyricsId(normalizedLyricsId);
    if (existing == null || existing.trackId != normalizedTrackId) {
      throw const NotFoundException('Lyrics version not found.');
    }
    if (!existing.isPersonalVersion || existing.ownerId != userId) {
      throw const ForbiddenException(
        'Protected or other users\' lyrics cannot be modified directly. Save a new personal version instead.',
      );
    }

    final parsedLines = _parseAndValidateLines(body['lines']);
    final rawVersionName = (body['versionName'] as String?)?.trim();
    if (rawVersionName != null &&
        rawVersionName.isNotEmpty &&
        (rawVersionName.length < 2 || rawVersionName.length > 80)) {
      throw const BadRequestException(
        'versionName must be between 2 and 80 characters.',
      );
    }
    final outputMode = (body['outputMode'] as String? ?? existing.outputMode)
        .trim()
        .toLowerCase();
    if (!_validModes.contains(outputMode)) {
      throw const BadRequestException(
        'Invalid outputMode. Expected source, roman, or translation.',
      );
    }
    final isSynchronized =
        body['isSynchronized'] as bool? ??
        parsedLines.any((l) => l.startTimeMs > 0 || l.endTimeMs > 0);
    final timingStatus = !isSynchronized
        ? 'static'
        : (parsedLines.any((l) => l.timingStale) ? 'stale' : 'synced');

    final updatedRecord = LyricsRecord(
      lyricsId: existing.lyricsId,
      trackId: existing.trackId,
      ownerId: userId,
      versionName: (rawVersionName != null && rawVersionName.isNotEmpty)
          ? rawVersionName
          : existing.versionName,
      parentVersionId: existing.parentVersionId,
      timingStatus: timingStatus,
      language: (body['language'] as String?)?.trim().isNotEmpty == true
          ? (body['language'] as String).trim().toLowerCase()
          : existing.language,
      outputMode: outputMode,
      isSynchronized: isSynchronized,
      isAiGenerated: existing.isAiGenerated,
      sourceLabel: existing.sourceLabel,
      translationLanguage:
          (body['translationLanguage'] as String?)?.trim() ??
          existing.translationLanguage,
      narrativeSummary:
          (body['narrativeSummary'] as String?)?.trim() ??
          existing.narrativeSummary,
      lines: parsedLines,
      versionNumber: existing.versionNumber,
      createdAt: existing.createdAt,
      updatedAt: DateTime.now().toUtc(),
    );

    final persisted = await _repository.updatePersonalVersion(updatedRecord);
    if (persisted == null) {
      throw const NotFoundException('Lyrics version not found.');
    }
    return persisted.toApiJson();
  }

  List<LyricsLineRecord> _parseAndValidateLines(Object? rawLines) {
    if (rawLines is! List || rawLines.isEmpty) {
      throw const BadRequestException(
        'At least one lyric line is required to save a lyrics version.',
      );
    }
    if (rawLines.length > 500) {
      throw const BadRequestException(
        'Lyrics version cannot exceed 500 lines.',
      );
    }

    final parsedLines = <LyricsLineRecord>[];
    for (final entry in rawLines) {
      if (entry is! Map<String, dynamic>) {
        throw const BadRequestException(
          'Each lyric line must be a JSON object.',
        );
      }
      final line = LyricsLineRecord.fromMap(entry);
      if (line.text.isEmpty) continue;
      if (line.startTimeMs < 0 || line.endTimeMs < 0) {
        throw const BadRequestException(
          'Lyric timestamps must be non-negative milliseconds.',
        );
      }
      if (line.endTimeMs > 0 && line.endTimeMs < line.startTimeMs) {
        throw const BadRequestException(
          'Line endTimeMs cannot be earlier than startTimeMs.',
        );
      }
      parsedLines.add(line);
    }
    if (parsedLines.isEmpty) {
      throw const BadRequestException(
        'Lyrics must contain at least one non-empty line.',
      );
    }
    return parsedLines;
  }

  /// Lists personal lyric versions owned by [userId] for [trackId].
  Future<Map<String, dynamic>> listPersonalVersions({
    required String trackId,
    required String userId,
  }) async {
    final normalizedTrackId = trackId.trim();
    if (normalizedTrackId.isEmpty) {
      throw const BadRequestException('Track ID is required.');
    }
    final versions = await _repository.listUserVersions(
      trackId: normalizedTrackId,
      userId: userId,
    );
    return <String, dynamic>{
      'trackId': normalizedTrackId,
      'versions': versions.map((v) => v.toApiJson()).toList(growable: false),
    };
  }

  /// Renames a user-owned personal lyrics version without modifying canonical
  /// track lyrics (SRS FR-LYR-08, FR-LYR-09, BR-001).
  Future<Map<String, dynamic>> renamePersonalVersion({
    required String trackId,
    required String lyricsId,
    required String userId,
    required String versionName,
  }) async {
    final normalizedTrackId = trackId.trim();
    final normalizedLyricsId = lyricsId.trim();
    final normalizedName = versionName.trim();
    if (normalizedTrackId.isEmpty || normalizedLyricsId.isEmpty) {
      throw const BadRequestException('Track ID and lyrics ID are required.');
    }
    if (normalizedName.length < 2 || normalizedName.length > 80) {
      throw const BadRequestException(
        'Version name must be between 2 and 80 characters.',
      );
    }

    final existing = await _repository.findByLyricsId(normalizedLyricsId);
    if (existing == null || existing.trackId != normalizedTrackId) {
      throw const NotFoundException('Lyrics version not found.');
    }
    if (!existing.isPersonalVersion || existing.ownerId != userId) {
      throw const ForbiddenException(
        'You can only rename your own personal lyric versions.',
      );
    }

    final updated = await _repository.renamePersonalVersion(
      lyricsId: normalizedLyricsId,
      ownerId: userId,
      versionName: normalizedName,
      updatedAt: DateTime.now().toUtc(),
    );
    if (updated == null) {
      throw const NotFoundException('Lyrics version not found.');
    }
    return updated.toApiJson();
  }

  /// Deletes a user-owned personal lyrics version while leaving canonical
  /// track lyrics intact (SRS FR-LYR-08, FR-LYR-09, BR-001).
  Future<Map<String, dynamic>> deletePersonalVersion({
    required String trackId,
    required String lyricsId,
    required String userId,
  }) async {
    final normalizedTrackId = trackId.trim();
    final normalizedLyricsId = lyricsId.trim();
    if (normalizedTrackId.isEmpty || normalizedLyricsId.isEmpty) {
      throw const BadRequestException('Track ID and lyrics ID are required.');
    }

    final existing = await _repository.findByLyricsId(normalizedLyricsId);
    if (existing == null || existing.trackId != normalizedTrackId) {
      throw const NotFoundException('Lyrics version not found.');
    }
    if (!existing.isPersonalVersion || existing.ownerId != userId) {
      throw const ForbiddenException(
        'You can only delete your own personal lyric versions.',
      );
    }

    await _repository.deletePersonalVersion(
      lyricsId: normalizedLyricsId,
      ownerId: userId,
    );
    return <String, dynamic>{
      'deleted': true,
      'trackId': normalizedTrackId,
      'lyricsId': normalizedLyricsId,
    };
  }

  String _generateLyricsId() {
    final bytes = List<int>.generate(8, (_) => _random.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'lyr_$hex';
  }
}
