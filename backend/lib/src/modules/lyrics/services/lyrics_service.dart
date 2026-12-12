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

    final rawLines = body['lines'];
    if (rawLines is! List || rawLines.isEmpty) {
      throw const BadRequestException(
        'At least one lyric line is required to save a lyrics version.',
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
      parsedLines.add(line);
    }
    if (parsedLines.isEmpty) {
      throw const BadRequestException(
        'Lyrics must contain at least one non-empty line.',
      );
    }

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

    final record = LyricsRecord(
      lyricsId: _generateLyricsId(),
      trackId: normalizedTrackId,
      ownerId: userId,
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

  String _generateLyricsId() {
    final bytes = List<int>.generate(8, (_) => _random.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'lyr_$hex';
  }
}
