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
  });

  final LyricsRepository _repository;
  final PythonLyricsGateway? _pythonLyricsGateway;
  final Random _random = Random.secure();

  static const Set<String> _validModes = <String>{
    'source',
    'roman',
    'translation',
  };

  /// Fetches the active lyrics payload for [trackId].
  ///
  /// When [userId] is authenticated and has saved a personal version, that
  /// personal version is preferred; otherwise falls back to canonical public
  /// lyrics (`ownerId == null`). Throws [NotFoundException] when no lyrics
  /// exist for [trackId].
  Future<Map<String, dynamic>> getTrackLyrics({
    required String trackId,
    String? userId,
    String? mode,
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
    record ??= await _repository.findCanonicalLyrics(normalizedTrackId);

    if (record == null) {
      throw const NotFoundException(
        'No lyrics are currently available for this track.',
      );
    }

    return record.toApiJson(requestedMode: normalizedMode);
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

  /// Forwards original lyrics generation preferences or automatic track context
  /// to the independent Python Lyrics Service (`POST /internal/v1/lyrics/generate`).
  ///
  /// Does not persist generated lyrics to MongoDB during Stage 3.
  Future<Map<String, dynamic>> generateLyrics({
    required Map<String, dynamic> body,
    String? requestId,
  }) async {
    final gateway = _pythonLyricsGateway;
    if (gateway == null || !gateway.isConfigured) {
      throw const ServiceUnavailableException(
        'The AI lyrics generation service is currently unavailable.',
        'lyrics_service_unavailable',
      );
    }

    final rawTrackContext = body['trackContext'] ?? body['track_context'];
    final trackContext = _parseTrackContext(rawTrackContext);
    final autoAnalyze =
        (body['autoAnalyze'] ?? body['auto_analyze']) == true ||
        trackContext != null;

    final theme = _readOptionalString(body['theme']);
    if (!autoAnalyze && (theme == null || theme.length < 3 || theme.length > 300)) {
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

    return gateway.generateLyrics(
      PythonLyricsGenerationRequest(
        theme: theme,
        genre: _readOptionalString(body['genre']),
        mood: _readOptionalString(body['mood']),
        songTitle: _readOptionalString(body['songTitle'] ?? body['song_title']),
        styleDescription: _readOptionalString(
          body['styleDescription'] ?? body['style_description'],
        ),
        structure: structure,
        length: _readOptionalString(body['length']),
        creativeInstructions: _readOptionalString(
          body['creativeInstructions'] ?? body['creative_instructions'],
        ),
        language: _readOptionalString(
          body['language'] ?? body['languageCode'] ?? body['language_code'],
        ),
        script: _readOptionalString(body['script']),
        trackContext: trackContext,
        autoAnalyze: autoAnalyze,
        requestId: requestId,
      ),
    );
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
