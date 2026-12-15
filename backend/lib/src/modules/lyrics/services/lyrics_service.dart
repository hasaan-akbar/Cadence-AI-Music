import 'dart:math';

import '../../../shared/exceptions/api_exception.dart';
import '../models/lyrics_record_model.dart';
import '../repositories/lyrics_repository.dart';

/// Business logic for Cadence AI synchronized lyrics retrieval and personal
/// user version persistence (SRS FR-LYR-01..11, BR-001).
class LyricsService {
  LyricsService(this._repository);

  final LyricsRepository _repository;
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
