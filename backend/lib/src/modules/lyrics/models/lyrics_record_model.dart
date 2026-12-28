import 'dart:convert';

/// Deterministic track identity and fingerprint helper (Stage 10.4).
///
/// Produces stable, restart-safe track fingerprints from normalized metadata
/// (never relying on title alone and rejecting temporary playback session IDs).
abstract final class TrackIdentityHelper {
  static final RegExp _nonAlnum = RegExp(r'[^a-z0-9\u0600-\u06FF\u0900-\u0A7F]+');
  static final RegExp _multiSpace = RegExp(r'\s+');
  static const Set<String> _placeholderValues = <String>{
    '',
    'unknown',
    'unknown artist',
    'unknown title',
    'unknown track',
    'untitled',
    'untitled track',
    'local device',
    'n/a',
    'null',
  };

  /// Returns `true` when [trackId] is a stable persistent identifier rather
  /// than an ephemeral playback/session ID.
  static bool isStableTrackId(String? trackId) {
    final trimmed = trackId?.trim() ?? '';
    if (trimmed.isEmpty) return false;
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('temp_') ||
        lower.startsWith('tmp_') ||
        lower.startsWith('session_') ||
        lower.startsWith('preview_')) {
      return false;
    }
    return true;
  }

  /// Normalizes a metadata token safely for deterministic fingerprinting.
  static String normalizeToken(String? raw) {
    if (raw == null) return '';
    final cleaned = raw
        .trim()
        .toLowerCase()
        .replaceAll(_nonAlnum, ' ')
        .replaceAll(_multiSpace, ' ')
        .trim();
    if (_placeholderValues.contains(cleaned)) return '';
    return cleaned;
  }

  /// Computes a deterministic fingerprint (`fp_<24 hex chars>`) from available
  /// track metadata. Requires at least two independent signals (e.g., title +
  /// artist, title + duration, or provider + sourceTrackId) so unrelated tracks
  /// sharing a title never collide.
  static String? computeFingerprint({
    String? title,
    String? artist,
    String? album,
    double? durationSeconds,
    String? sourceProvider,
    String? sourceTrackId,
  }) {
    final normProvider = normalizeToken(sourceProvider);
    final normSourceId = sourceTrackId?.trim().toLowerCase() ?? '';
    if (normProvider.isNotEmpty && normSourceId.isNotEmpty) {
      return 'fp_${_deterministicHex('provider:$normProvider|id:$normSourceId')}';
    }

    final normTitle = normalizeToken(title);
    final normArtist = normalizeToken(artist);
    final normAlbum = normalizeToken(album);
    final durationBucket = (durationSeconds != null && durationSeconds > 0)
        ? (durationSeconds / 5.0).round() * 5
        : 0;

    final signalCount = <bool>[
      normTitle.isNotEmpty,
      normArtist.isNotEmpty,
      normAlbum.isNotEmpty,
      durationBucket > 0,
    ].where((b) => b).length;

    // Never compute a fingerprint from track title alone.
    if (normTitle.isEmpty || signalCount < 2) {
      return null;
    }

    final canonical =
        't:$normTitle|a:$normArtist|al:$normAlbum|d:$durationBucket';
    return 'fp_${_deterministicHex(canonical)}';
  }

  /// Pure-Dart deterministic 96-bit hex digest (three independent 32-bit FNV-1a
  /// lanes) so fingerprinting needs zero external dependencies and is identical
  /// across restarts and platforms.
  static String _deterministicHex(String input) {
    final bytes = utf8.encode(input);
    const seeds = <int>[0x811c9dc5, 0x9e3779b9, 0x243f6a88];
    final buf = StringBuffer();
    for (final seed in seeds) {
      var hash = seed;
      for (final b in bytes) {
        hash ^= b;
        hash = (hash * 0x01000193) & 0xffffffff;
      }
      buf.write(hash.toRadixString(16).padLeft(8, '0'));
    }
    return buf.toString();
  }

  /// Builds the canonical uniqueness key for a shared persistent lyrics variant.
  static String buildVariantKey({
    required String trackIdentity,
    required String displayLanguage,
    required String lyricsType,
    required String lyricsSource,
  }) {
    final id = trackIdentity.trim().toLowerCase();
    final lang = displayLanguage.trim().toLowerCase();
    final type = lyricsType.trim().toLowerCase();
    final src = lyricsSource.trim().toLowerCase();
    return '$id|$lang|$type|$src';
  }
}

/// Single structured lyric line persisted inside a [LyricsSectionRecord].
class LyricsSectionLineRecord {
  const LyricsSectionLineRecord({
    required this.text,
    this.startTimeMs,
    this.endTimeMs,
    this.timestampSource,
  });

  final String text;
  final int? startTimeMs;
  final int? endTimeMs;
  final String? timestampSource;

  bool get hasTimestamp =>
      (startTimeMs != null && startTimeMs! > 0) ||
      (endTimeMs != null && endTimeMs! > 0);

  factory LyricsSectionLineRecord.fromMap(Map<String, dynamic> map) {
    final rawStart = map['startTimeMs'] ?? map['start_time_ms'];
    final rawEnd = map['endTimeMs'] ?? map['end_time_ms'];
    return LyricsSectionLineRecord(
      text: (map['text'] as String? ?? '').trim(),
      startTimeMs: rawStart is num ? rawStart.toInt() : null,
      endTimeMs: rawEnd is num ? rawEnd.toInt() : null,
      timestampSource: _cleanOptional(
        (map['timestampSource'] ?? map['timestamp_source']) as String?,
      ),
    );
  }

  Map<String, dynamic> toDocument() => <String, dynamic>{
    'text': text,
    if (startTimeMs != null) 'start_time_ms': startTimeMs,
    if (endTimeMs != null) 'end_time_ms': endTimeMs,
    if (timestampSource != null) 'timestamp_source': timestampSource,
  };
  Map<String, dynamic> toApiJson() => toDocument();
}

/// Structured song section persisted on Stage 10.4 generated lyrics variants.
class LyricsSectionRecord {
  const LyricsSectionRecord({
    required this.sectionType,
    required this.title,
    required this.lines,
  });

  final String sectionType;
  final String title;
  final List<LyricsSectionLineRecord> lines;

  bool get isValid => title.trim().isNotEmpty && lines.isNotEmpty;

  factory LyricsSectionRecord.fromMap(Map<String, dynamic> map) {
    final rawLines = map['lines'];
    final parsed = <LyricsSectionLineRecord>[];
    if (rawLines is Iterable) {
      for (final item in rawLines) {
        if (item is Map<String, dynamic>) {
          final line = LyricsSectionLineRecord.fromMap(item);
          if (line.text.isNotEmpty) parsed.add(line);
        } else if (item is String && item.trim().isNotEmpty) {
          parsed.add(LyricsSectionLineRecord(text: item.trim()));
        }
      }
    }
    return LyricsSectionRecord(
      sectionType:
          (map['section_type'] ?? map['sectionType'] ?? 'verse')
              .toString()
              .trim()
              .toLowerCase(),
      title: (map['title'] as String? ?? '').trim(),
      lines: List<LyricsSectionLineRecord>.unmodifiable(parsed),
    );
  }

  Map<String, dynamic> toDocument() => <String, dynamic>{
    'section_type': sectionType,
    'title': title,
    'lines': lines.map((l) => l.toDocument()).toList(growable: false),
  };

  Map<String, dynamic> toApiJson() => toDocument();
}

/// Domain models for MongoDB `lyrics` collection documents
/// (SRS FR-LYR-01..11, US-06..08, Phase 10 Stage 10.4).
class LyricsLineRecord {
  const LyricsLineRecord({
    required this.startTimeMs,
    required this.endTimeMs,
    required this.text,
    this.romanText,
    this.translation,
    this.confidence,
    this.timingStale = false,
    this.timestampSource,
  });

  final int startTimeMs;
  final int endTimeMs;
  final String text;
  final String? romanText;
  final String? translation;
  final double? confidence;
  final bool timingStale;
  final String? timestampSource;

  factory LyricsLineRecord.fromMap(Map<String, dynamic> map) {
    final rawConf = map['confidence'];
    return LyricsLineRecord(
      startTimeMs: (map['startTimeMs'] as num?)?.toInt() ?? 0,
      endTimeMs: (map['endTimeMs'] as num?)?.toInt() ?? 0,
      text: (map['text'] as String? ?? '').trim(),
      romanText: _cleanOptional(map['romanText'] as String?),
      translation: _cleanOptional(map['translation'] as String?),
      confidence: rawConf is num ? rawConf.toDouble().clamp(0.0, 1.0) : null,
      timingStale: map['timingStale'] as bool? ?? false,
      timestampSource: _cleanOptional(
        (map['timestampSource'] ?? map['timestamp_source']) as String?,
      ),
    );
  }

  Map<String, dynamic> toDocument() {
    return <String, dynamic>{
      'startTimeMs': startTimeMs,
      'endTimeMs': endTimeMs,
      'text': text,
      if (romanText != null) 'romanText': romanText,
      if (translation != null) 'translation': translation,
      if (confidence != null) 'confidence': confidence,
      if (timingStale) 'timingStale': true,
      if (timestampSource != null) 'timestampSource': timestampSource,
    };
  }

  Map<String, dynamic> toApiJson() => toDocument();
}

class LyricsRecord {
  const LyricsRecord({
    required this.lyricsId,
    required this.trackId,
    this.ownerId,
    this.variantKey,
    this.trackFingerprint,
    this.trackTitle,
    this.artist,
    this.album,
    this.versionName,
    this.parentVersionId,
    this.timingStatus,
    this.timestampProvenance,
    this.language = 'en',
    this.sourceLanguage,
    this.displayLanguage,
    this.outputMode = 'source',
    this.isSynchronized = false,
    this.isAiGenerated = false,
    this.sourceLabel = 'Verified Lyrics',
    this.lyricsSource,
    this.lyricsType,
    this.generationProvider,
    this.generationModel,
    this.genre,
    this.mood,
    this.script,
    this.textDirection,
    this.nativeLanguageName,
    this.languageName,
    this.sections = const <LyricsSectionRecord>[],
    this.lyricsText,
    this.structure = const <String>[],
    this.status = 'ready',
    this.isTranslation = false,
    this.translationOf,
    this.translatedAt,
    this.translationLanguage,
    this.narrativeSummary,
    this.lines = const <LyricsLineRecord>[],
    this.versionNumber = 1,
    required this.createdAt,
    required this.updatedAt,
  });

  final String lyricsId;
  final String trackId;

  /// Null for canonical & shared AI-generated variants; set to the owning
  /// user's `userId` for personal user-edited lyric versions (SRS BR-001).
  final String? ownerId;

  /// Unique sparse key (`trackId|displayLanguage|lyricsType|lyricsSource`)
  /// set ONLY on shared Stage 10.4 persistent variants so personal user
  /// versions and legacy canonical documents never collide.
  final String? variantKey;
  final String? trackFingerprint;
  final String? trackTitle;
  final String? artist;
  final String? album;
  final String? versionName;
  final String? parentVersionId;
  final String? timingStatus;
  final String? timestampProvenance;
  final String language;
  final String? sourceLanguage;
  final String? displayLanguage;
  final String outputMode;
  final bool isSynchronized;
  final bool isAiGenerated;
  final String sourceLabel;
  final String? lyricsSource;
  final String? lyricsType;
  final String? generationProvider;
  final String? generationModel;
  final String? genre;
  final String? mood;
  final String? script;
  final String? textDirection;
  final String? nativeLanguageName;
  final String? languageName;
  final List<LyricsSectionRecord> sections;
  final String? lyricsText;
  final List<String> structure;
  final String status;
  final bool isTranslation;
  final String? translationOf;
  final DateTime? translatedAt;
  final String? translationLanguage;
  final String? narrativeSummary;
  final List<LyricsLineRecord> lines;
  final int versionNumber;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPersonalVersion => ownerId != null && ownerId!.isNotEmpty;

  String get effectiveSourceLanguage =>
      (sourceLanguage != null && sourceLanguage!.isNotEmpty)
      ? sourceLanguage!
      : language;

  String get effectiveDisplayLanguage =>
      (displayLanguage != null && displayLanguage!.isNotEmpty)
      ? displayLanguage!
      : language;

  String get effectiveLyricsSource =>
      (lyricsSource != null && lyricsSource!.isNotEmpty)
      ? lyricsSource!
      : (isPersonalVersion
            ? 'personal_edit'
            : (isAiGenerated ? 'ai_generated' : 'canonical'));

  String get effectiveLyricsType =>
      (lyricsType != null && lyricsType!.isNotEmpty)
      ? lyricsType!
      : (isAiGenerated ? 'original' : (isSynchronized ? 'synced' : 'static'));

  bool get hasRomanTransliteration =>
      lines.any((l) => l.romanText != null && l.romanText!.isNotEmpty);

  bool get hasTranslation =>
      lines.any((l) => l.translation != null && l.translation!.isNotEmpty);

  String get resolvedTimingStatus {
    if (timingStatus != null && timingStatus!.isNotEmpty) {
      return timingStatus!;
    }
    if (!isSynchronized) return 'static';
    if (lines.any((l) => l.timingStale)) return 'stale';
    return 'synced';
  }

  List<String> get availableModes => <String>[
    'source',
    if (hasRomanTransliteration) 'roman',
    if (hasTranslation) 'translation',
  ];

  factory LyricsRecord.fromDocument(Map<String, dynamic> doc) {
    final rawLines = doc['lines'] as Iterable? ?? const <dynamic>[];
    final rawSections = doc['sections'] as Iterable? ?? const <dynamic>[];
    final rawStructure = doc['structure'] as Iterable? ?? const <dynamic>[];
    final created = _parseDate(doc['createdAt']);
    final updated = _parseDate(doc['updatedAt'], fallback: created);
    return LyricsRecord(
      lyricsId: doc['lyricsId'] as String? ?? '',
      trackId: doc['trackId'] as String? ?? '',
      ownerId: _cleanOptional(doc['ownerId'] as String?),
      variantKey: _cleanOptional(doc['variantKey'] as String?),
      trackFingerprint: _cleanOptional(
        (doc['trackFingerprint'] ?? doc['track_fingerprint']) as String?,
      ),
      trackTitle: _cleanOptional(
        (doc['trackTitle'] ?? doc['track_title']) as String?,
      ),
      artist: _cleanOptional(doc['artist'] as String?),
      album: _cleanOptional(doc['album'] as String?),
      versionName: _cleanOptional(doc['versionName'] as String?),
      parentVersionId: _cleanOptional(doc['parentVersionId'] as String?),
      timingStatus: _cleanOptional(doc['timingStatus'] as String?),
      timestampProvenance: _cleanOptional(
        (doc['timestampProvenance'] ?? doc['timestamp_provenance']) as String?,
      ),
      language: (doc['language'] as String? ?? 'en').trim().toLowerCase(),
      sourceLanguage: _cleanOptional(
        (doc['sourceLanguage'] ?? doc['source_language']) as String?,
      )?.toLowerCase(),
      displayLanguage: _cleanOptional(
        (doc['displayLanguage'] ?? doc['display_language']) as String?,
      )?.toLowerCase(),
      outputMode: (doc['outputMode'] as String? ?? 'source').trim(),
      isSynchronized: doc['isSynchronized'] as bool? ?? false,
      isAiGenerated: doc['isAiGenerated'] as bool? ?? false,
      sourceLabel: (doc['sourceLabel'] as String? ?? 'Verified Lyrics').trim(),
      lyricsSource: _cleanOptional(
        (doc['lyricsSource'] ?? doc['lyrics_source']) as String?,
      ),
      lyricsType: _cleanOptional(
        (doc['lyricsType'] ?? doc['lyrics_type']) as String?,
      ),
      generationProvider: _cleanOptional(
        (doc['generationProvider'] ?? doc['generation_provider']) as String?,
      ),
      generationModel: _cleanOptional(
        (doc['generationModel'] ?? doc['generation_model']) as String?,
      ),
      genre: _cleanOptional(doc['genre'] as String?),
      mood: _cleanOptional(doc['mood'] as String?),
      script: _cleanOptional(doc['script'] as String?),
      textDirection: _cleanOptional(
        (doc['textDirection'] ?? doc['text_direction']) as String?,
      ),
      nativeLanguageName: _cleanOptional(
        (doc['nativeLanguageName'] ?? doc['native_language_name']) as String?,
      ),
      languageName: _cleanOptional(doc['languageName'] as String?),
      sections: rawSections
          .whereType<Map<String, dynamic>>()
          .map(LyricsSectionRecord.fromMap)
          .where((s) => s.isValid)
          .toList(growable: false),
      lyricsText: _cleanOptional(
        (doc['lyricsText'] ?? doc['lyrics']) as String?,
      ),
      structure: rawStructure
          .whereType<String>()
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList(growable: false),
      status: _cleanOptional(doc['status'] as String?) ?? 'ready',
      isTranslation:
          (doc['isTranslation'] ?? doc['is_translation']) as bool? ?? false,
      translationOf: _cleanOptional(
        (doc['translationOf'] ?? doc['translation_of']) as String?,
      ),
      translatedAt: (doc['translatedAt'] ?? doc['translated_at']) != null
          ? _parseDate(doc['translatedAt'] ?? doc['translated_at'])
          : null,
      translationLanguage: _cleanOptional(
        doc['translationLanguage'] as String?,
      ),
      narrativeSummary: _cleanOptional(doc['narrativeSummary'] as String?),
      lines: rawLines
          .whereType<Map<String, dynamic>>()
          .map(LyricsLineRecord.fromMap)
          .where((l) => l.text.isNotEmpty)
          .toList(growable: false),
      versionNumber:
          ((doc['versionNumber'] ?? doc['version']) as num?)?.toInt() ?? 1,
      createdAt: created,
      updatedAt: updated,
    );
  }

  Map<String, dynamic> toDocument() {
    return <String, dynamic>{
      'lyricsId': lyricsId,
      'trackId': trackId,
      'ownerId': ownerId,
      if (variantKey != null) 'variantKey': variantKey,
      if (trackFingerprint != null) 'trackFingerprint': trackFingerprint,
      if (trackTitle != null) 'trackTitle': trackTitle,
      if (artist != null) 'artist': artist,
      if (album != null) 'album': album,
      if (versionName != null) 'versionName': versionName,
      if (parentVersionId != null) 'parentVersionId': parentVersionId,
      'timingStatus': resolvedTimingStatus,
      if (timestampProvenance != null)
        'timestampProvenance': timestampProvenance,
      'language': language,
      if (sourceLanguage != null) 'sourceLanguage': sourceLanguage,
      if (displayLanguage != null) 'displayLanguage': displayLanguage,
      'outputMode': outputMode,
      'isSynchronized': isSynchronized,
      'isAiGenerated': isAiGenerated,
      'sourceLabel': sourceLabel,
      if (lyricsSource != null) 'lyricsSource': lyricsSource,
      if (lyricsType != null) 'lyricsType': lyricsType,
      if (generationProvider != null) 'generationProvider': generationProvider,
      if (generationModel != null) 'generationModel': generationModel,
      if (genre != null) 'genre': genre,
      if (mood != null) 'mood': mood,
      if (script != null) 'script': script,
      if (textDirection != null) 'textDirection': textDirection,
      if (nativeLanguageName != null) 'nativeLanguageName': nativeLanguageName,
      if (languageName != null) 'languageName': languageName,
      if (sections.isNotEmpty)
        'sections': sections.map((s) => s.toDocument()).toList(growable: false),
      if (lyricsText != null) 'lyrics': lyricsText,
      if (structure.isNotEmpty) 'structure': structure,
      'status': status,
      if (isTranslation) 'isTranslation': true,
      if (translationOf != null) 'translationOf': translationOf,
      if (translatedAt != null)
        'translatedAt': translatedAt!.toUtc().toIso8601String(),
      if (translationLanguage != null)
        'translationLanguage': translationLanguage,
      if (narrativeSummary != null) 'narrativeSummary': narrativeSummary,
      'lines': lines.map((l) => l.toDocument()).toList(growable: false),
      'versionNumber': versionNumber,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
    };
  }

  Map<String, dynamic> toApiJson({
    String? requestedMode,
    bool? fromPersistentStorage,
  }) {
    final resolvedMode =
        (requestedMode != null && availableModes.contains(requestedMode))
        ? requestedMode
        : outputMode;
    return <String, dynamic>{
      'lyricsId': lyricsId,
      'trackId': trackId,
      if (trackFingerprint != null) 'trackFingerprint': trackFingerprint,
      if (trackTitle != null) 'trackTitle': trackTitle,
      if (artist != null) 'artist': artist,
      if (album != null) 'album': album,
      'ownerId': ownerId,
      'versionName':
          versionName ??
          (isPersonalVersion
              ? 'Personal Edit v$versionNumber'
              : 'Original Lyrics'),
      if (parentVersionId != null) 'parentVersionId': parentVersionId,
      'timingStatus': resolvedTimingStatus,
      if (timestampProvenance != null)
        'timestampProvenance': timestampProvenance,
      'language': effectiveDisplayLanguage,
      'sourceLanguage': effectiveSourceLanguage,
      'displayLanguage': effectiveDisplayLanguage,
      'outputMode': resolvedMode,
      'availableModes': availableModes,
      'isSynchronized': isSynchronized,
      'isAiGenerated': isAiGenerated,
      'sourceLabel': sourceLabel,
      'lyricsSource': effectiveLyricsSource,
      'lyricsType': effectiveLyricsType,
      if (generationProvider != null) 'generationProvider': generationProvider,
      if (generationModel != null) 'generationModel': generationModel,
      if (sections.isNotEmpty)
        'sections': sections.map((s) => s.toApiJson()).toList(growable: false),
      if (lyricsText != null) 'lyrics': lyricsText,
      if (structure.isNotEmpty) 'structure': structure,
      'status': status,
      'isTranslation': isTranslation,
      if (translationOf != null) 'translationOf': translationOf,
      if (translatedAt != null)
        'translatedAt': translatedAt!.toUtc().toIso8601String(),
      'translationLanguage': translationLanguage,
      'narrativeSummary': narrativeSummary,
      'hasPersonalVersion': isPersonalVersion,
      'versionNumber': versionNumber,
      'lines': lines.map((l) => l.toApiJson()).toList(growable: false),
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      if (fromPersistentStorage != null)
        'fromPersistentStorage': fromPersistentStorage,
    };
  }

  /// Renders a persisted Stage 10.4 AI variant into the exact response shape
  /// expected by `POST /api/v1/lyrics/generate` callers (Stage 3 + Stage 10.3
  /// + Stage 10.4), including `cached` / `fromPersistentStorage` indicators.
  Map<String, dynamic> toGenerationApiJson({required bool cached}) {
    final flatLyrics =
        lyricsText ??
        (sections.isNotEmpty
            ? sections
                  .map(
                    (s) => <String>[
                      '[${s.title}]',
                      ...s.lines.map((l) => l.text),
                    ].join('\n'),
                  )
                  .join('\n\n')
            : lines.map((l) => l.text).join('\n'));
    final resolvedStructure = structure.isNotEmpty
        ? structure
        : sections.map((s) => s.title).toList(growable: false);
    final wordCount = flatLyrics
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;

    return <String, dynamic>{
      'status': 'generated',
      'lyricsId': lyricsId,
      'trackId': trackId,
      if (trackFingerprint != null) 'trackFingerprint': trackFingerprint,
      'title': trackTitle,
      'lyrics': flatLyrics,
      'sections': sections.map((s) => s.toApiJson()).toList(growable: false),
      'lyrics_type': effectiveLyricsType,
      'lyrics_source': effectiveLyricsSource,
      'source_language': effectiveSourceLanguage,
      'display_language': effectiveDisplayLanguage,
      'genre': genre ?? 'Pop',
      'mood': mood ?? 'Emotional',
      'language_code': effectiveDisplayLanguage,
      'language': languageName ?? effectiveDisplayLanguage,
      if (nativeLanguageName != null)
        'native_language_name': nativeLanguageName,
      'script': script ?? 'Latin',
      'text_direction': textDirection ?? 'ltr',
      'structure': resolvedStructure,
      'provider': generationProvider ?? 'groq',
      if (generationModel != null) 'model': generationModel,
      'generated_at': createdAt.toUtc().toIso8601String(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'version': versionNumber,
      'cached': cached,
      'fromPersistentStorage': cached,
      'metadata': <String, Object?>{
        'section_count': sections.isNotEmpty
            ? sections.length
            : resolvedStructure.length,
        'word_count': wordCount,
        'policy_check_passed': true,
      },
      'message': cached
          ? 'Loaded saved lyrics from persistent storage.'
          : 'Original lyrics generated and saved successfully.',
    };
  }

  /// Renders a persisted Stage 10.5 translated variant into the API response
  /// shape returned by `POST /api/v1/lyrics/translate`.
  Map<String, dynamic> toTranslationApiJson({required bool cached}) {
    final flatLyrics =
        lyricsText ??
        (sections.isNotEmpty
            ? sections
                  .map(
                    (s) => <String>[
                      '[${s.title}]',
                      ...s.lines.map((l) => l.text),
                    ].join('\n'),
                  )
                  .join('\n\n')
            : lines.map((l) => l.text).join('\n'));
    final resolvedStructure = structure.isNotEmpty
        ? structure
        : sections.map((s) => s.title).toList(growable: false);

    return <String, dynamic>{
      'status': 'translated',
      'lyricsId': lyricsId,
      'trackId': trackId,
      if (trackFingerprint != null) 'trackFingerprint': trackFingerprint,
      'title': trackTitle,
      'source_language': effectiveSourceLanguage,
      'display_language': effectiveDisplayLanguage,
      'is_translation': true,
      'translation_of': translationOf,
      'lyrics_type': 'translation',
      'lyrics_source': effectiveLyricsSource,
      'isSynchronized': isSynchronized,
      'is_synchronized': isSynchronized,
      'timingStatus': timingStatus ?? 'unavailable',
      'timing_status': timingStatus ?? 'unavailable',
      'timestampProvenance': timestampProvenance ?? 'unavailable',
      'timestamp_provenance': timestampProvenance ?? 'unavailable',
      'sections': sections.map((s) => s.toApiJson()).toList(growable: false),
      'lyrics': flatLyrics,
      'structure': resolvedStructure,
      'language': languageName ?? effectiveDisplayLanguage,
      if (nativeLanguageName != null)
        'native_language_name': nativeLanguageName,
      'script': script ?? 'Latin',
      'text_direction': textDirection ?? 'ltr',
      'provider': generationProvider ?? 'groq',
      if (generationModel != null) 'model': generationModel,
      'translated_at': (translatedAt ?? updatedAt).toUtc().toIso8601String(),
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'version': versionNumber,
      'cached': cached,
      'fromPersistentStorage': cached,
      'lines': lines.map((l) => l.toApiJson()).toList(growable: false),
      'message': cached
          ? 'Loaded saved translation from persistent storage.'
          : 'Lyrics translated and saved successfully.',
    };
  }
}

String? _cleanOptional(String? value) {
  final trimmed = value?.trim();
  if (trimmed == null || trimmed.isEmpty) return null;
  return trimmed;
}

DateTime _parseDate(Object? value, {DateTime? fallback}) {
  if (value is DateTime) return value.toUtc();
  if (value is String) {
    final parsed = DateTime.tryParse(value);
    if (parsed != null) return parsed.toUtc();
  }
  return (fallback ?? DateTime.now()).toUtc();
}
