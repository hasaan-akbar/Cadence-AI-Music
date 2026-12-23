import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../../core/utils/logger.dart';
import '../../local_music/services/local_music_platform_channel.dart';

/// Per-line timing delta preserved inside a local [LyricsSyncDraft].
class LyricsSyncDraftLine {
  const LyricsSyncDraftLine({
    required this.lineIndex,
    required this.originalStartTimeMs,
    this.originalEndTimeMs,
    required this.modifiedStartTimeMs,
    this.modifiedEndTimeMs,
    this.text = '',
    this.transliteratedText,
  });

  final int lineIndex;
  final int originalStartTimeMs;
  final int? originalEndTimeMs;
  final int modifiedStartTimeMs;
  final int? modifiedEndTimeMs;
  final String text;
  final String? transliteratedText;

  bool get hasValidTimestamps {
    if (originalStartTimeMs < 0 || modifiedStartTimeMs < 0) return false;
    if (originalEndTimeMs != null &&
        originalEndTimeMs! > 0 &&
        originalEndTimeMs! <= originalStartTimeMs) {
      return false;
    }
    if (modifiedEndTimeMs != null &&
        modifiedEndTimeMs! > 0 &&
        modifiedEndTimeMs! <= modifiedStartTimeMs) {
      return false;
    }
    return true;
  }

  bool get isModified =>
      modifiedStartTimeMs != originalStartTimeMs ||
      (modifiedEndTimeMs ?? 0) != (originalEndTimeMs ?? 0);

  Map<String, dynamic> toMap() => <String, dynamic>{
    'lineIndex': lineIndex,
    'originalStartTimeMs': originalStartTimeMs,
    if (originalEndTimeMs != null && originalEndTimeMs! > 0)
      'originalEndTimeMs': originalEndTimeMs,
    'modifiedStartTimeMs': modifiedStartTimeMs,
    if (modifiedEndTimeMs != null && modifiedEndTimeMs! > 0)
      'modifiedEndTimeMs': modifiedEndTimeMs,
    'text': text,
    if (transliteratedText != null) 'transliteratedText': transliteratedText,
  };

  static LyricsSyncDraftLine? fromMap(Map<String, dynamic> map) {
    final lineIndex = _asInt(map['lineIndex']);
    final origStart = _asInt(map['originalStartTimeMs']);
    final modStart = _asInt(map['modifiedStartTimeMs']);
    if (lineIndex == null || origStart == null || modStart == null) {
      return null;
    }
    final origEnd = _asInt(map['originalEndTimeMs']);
    final modEnd = _asInt(map['modifiedEndTimeMs']);
    final line = LyricsSyncDraftLine(
      lineIndex: lineIndex,
      originalStartTimeMs: origStart,
      originalEndTimeMs: origEnd,
      modifiedStartTimeMs: modStart,
      modifiedEndTimeMs: modEnd,
      text: (map['text'] as String?) ?? '',
      transliteratedText: map['transliteratedText'] as String?,
    );
    return line.hasValidTimestamps ? line : null;
  }
}

/// Versioned local draft record for unsaved manual lyrics timing adjustments.
///
/// Stored strictly on-device in app-private storage. Never stores JWT tokens,
/// passwords, or sensitive credentials, and remains strictly separate from
/// MongoDB Atlas personal lyrics persistence.
class LyricsSyncDraft {
  const LyricsSyncDraft({
    this.schemaVersion = currentSchemaVersion,
    required this.draftKey,
    this.trackId,
    this.lyricsId,
    this.userId,
    required this.lyricsSource,
    this.originalVersion = 1,
    this.languageCode = 'en',
    this.script = 'Latin',
    this.textDirection = 'ltr',
    this.romanization,
    required this.lines,
    required this.modifiedAt,
  });

  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String draftKey;
  final String? trackId;
  final String? lyricsId;
  final String? userId;
  final String lyricsSource;
  final int originalVersion;
  final String languageCode;
  final String script;
  final String textDirection;
  final String? romanization;
  final List<LyricsSyncDraftLine> lines;
  final DateTime modifiedAt;

  bool get hasAnyModifications => lines.any((l) => l.isModified);

  Map<String, dynamic> toMap() => <String, dynamic>{
    'schemaVersion': schemaVersion,
    'draftKey': draftKey,
    if (trackId != null && trackId!.isNotEmpty) 'trackId': trackId,
    if (lyricsId != null && lyricsId!.isNotEmpty) 'lyricsId': lyricsId,
    if (userId != null && userId!.isNotEmpty) 'userId': userId,
    'lyricsSource': lyricsSource,
    'originalVersion': originalVersion,
    'languageCode': languageCode,
    'script': script,
    'textDirection': textDirection,
    if (romanization != null && romanization!.isNotEmpty)
      'romanization': romanization,
    'lines': lines.map((l) => l.toMap()).toList(growable: false),
    'modifiedAt': modifiedAt.toUtc().toIso8601String(),
  };

  static LyricsSyncDraft? fromMap(Map<String, dynamic> map) {
    final schemaVersion = _asInt(map['schemaVersion']);
    if (schemaVersion != currentSchemaVersion) return null;

    final draftKey = (map['draftKey'] as String?)?.trim() ?? '';
    if (draftKey.isEmpty) return null;

    final rawLines = map['lines'];
    if (rawLines is! List || rawLines.isEmpty) return null;

    final parsedLines = <LyricsSyncDraftLine>[];
    for (final entry in rawLines) {
      if (entry is! Map<dynamic, dynamic>) return null;
      final parsed = LyricsSyncDraftLine.fromMap(
        Map<String, dynamic>.from(entry),
      );
      if (parsed == null) return null;
      parsedLines.add(parsed);
    }

    final rawModified = map['modifiedAt'];
    final modifiedAt = rawModified is String
        ? DateTime.tryParse(rawModified)?.toUtc()
        : null;
    if (modifiedAt == null) return null;

    final originalVersion = _asInt(map['originalVersion']) ?? 1;
    if (originalVersion < 1) return null;

    return LyricsSyncDraft(
      schemaVersion: schemaVersion!,
      draftKey: draftKey,
      trackId: (map['trackId'] as String?)?.trim(),
      lyricsId: (map['lyricsId'] as String?)?.trim(),
      userId: (map['userId'] as String?)?.trim(),
      lyricsSource: (map['lyricsSource'] as String?)?.trim() ?? 'user_created',
      originalVersion: originalVersion,
      languageCode: (map['languageCode'] as String?)?.trim() ?? 'en',
      script: (map['script'] as String?)?.trim() ?? 'Latin',
      textDirection: (map['textDirection'] as String?)?.trim() ?? 'ltr',
      romanization: (map['romanization'] as String?)?.trim(),
      lines: List<LyricsSyncDraftLine>.unmodifiable(parsedLines),
      modifiedAt: modifiedAt,
    );
  }
}

/// Manages atomic local draft persistence, validation, recovery, and cleanup
/// for Phase 6 Stage 4 synchronization editing.
///
/// Reuses Cadence AI's app-private JSON file persistence architecture (no extra
/// storage dependencies).
class LyricsSyncDraftService {
  LyricsSyncDraftService({
    LocalMusicPlatformGateway? platformGateway,
    String? storageDirectoryPath,
  }) : _gateway = platformGateway,
       _explicitStorageDirectoryPath = storageDirectoryPath;

  final LocalMusicPlatformGateway? _gateway;
  final String? _explicitStorageDirectoryPath;
  String? _cachedDirectoryPath;
  Future<void> _writeChain = Future<void>.value();

  static const String _subDirectoryName = 'lyrics_sync_drafts';
  static final RegExp _safeKeyPattern = RegExp(r'[^a-zA-Z0-9_-]');

  bool get _isHeadlessTestWithoutExplicitPath =>
      _explicitStorageDirectoryPath == null &&
      Platform.environment.containsKey('FLUTTER_TEST');

  /// Computes a deterministic, filesystem-safe draft key scoping drafts strictly
  /// to a specific lyrics document or track.
  static String buildDraftKey({String? lyricsId, String? trackId}) {
    final lid = lyricsId?.trim() ?? '';
    if (lid.isNotEmpty) {
      return 'doc_${lid.replaceAll(_safeKeyPattern, '_')}';
    }
    final tid = trackId?.trim() ?? '';
    if (tid.isNotEmpty) {
      return 'trk_${tid.replaceAll(_safeKeyPattern, '_')}';
    }
    return '';
  }

  /// Validates that [draft] is intact, has valid timestamps, has actual
  /// modifications, and belongs strictly to the expected track/document/user.
  bool validateDraft(
    LyricsSyncDraft draft, {
    String? expectedTrackId,
    String? expectedLyricsId,
    String? expectedUserId,
    int? expectedLineCount,
  }) {
    if (draft.schemaVersion != LyricsSyncDraft.currentSchemaVersion) {
      return false;
    }
    if (draft.lines.isEmpty || !draft.hasAnyModifications) {
      return false;
    }
    if (expectedLineCount != null && draft.lines.length != expectedLineCount) {
      return false;
    }
    if (expectedLyricsId != null && expectedLyricsId.trim().isNotEmpty) {
      if (draft.lyricsId != expectedLyricsId.trim()) return false;
    }
    if (expectedTrackId != null && expectedTrackId.trim().isNotEmpty) {
      if (draft.trackId != null &&
          draft.trackId!.isNotEmpty &&
          draft.trackId != expectedTrackId.trim()) {
        return false;
      }
    }
    if (expectedUserId != null && expectedUserId.trim().isNotEmpty) {
      if (draft.userId != null &&
          draft.userId!.isNotEmpty &&
          draft.userId != expectedUserId.trim()) {
        return false;
      }
    }
    for (var i = 0; i < draft.lines.length; i++) {
      final line = draft.lines[i];
      if (line.lineIndex != i || !line.hasValidTimestamps) {
        return false;
      }
    }
    return true;
  }

  /// Atomically saves [draft] to app-private storage using `.tmp` write + rename.
  Future<bool> saveDraft(LyricsSyncDraft draft) async {
    if (draft.draftKey.trim().isEmpty) return false;
    if (_isHeadlessTestWithoutExplicitPath || kIsWeb) return true;

    final completer = Completer<bool>();
    _writeChain = _writeChain.then((_) async {
      try {
        final file = await _resolveDraftFile(draft.draftKey);
        if (file == null) {
          completer.complete(false);
          return;
        }
        if (!await file.parent.exists()) {
          await file.parent.create(recursive: true);
        }
        final encoded = jsonEncode(draft.toMap());
        final tmp = File('${file.path}.tmp');
        await tmp.writeAsString(encoded, flush: true);
        if (await file.exists()) {
          await file.delete();
        }
        await tmp.rename(file.path);
        completer.complete(true);
      } catch (e) {
        AppLogger.warning(
          'Failed to save lyrics sync draft: ${e.runtimeType}',
          tag: 'LyricsSyncDraftService',
        );
        completer.complete(false);
      }
    });
    return completer.future;
  }

  /// Loads a raw draft for [draftKey], returning `null` if missing or corrupted.
  Future<LyricsSyncDraft?> loadDraft(String draftKey) async {
    if (draftKey.trim().isEmpty) return null;
    if (_isHeadlessTestWithoutExplicitPath || kIsWeb) return null;

    final file = await _resolveDraftFile(draftKey);
    if (file == null || !await file.exists()) return null;

    try {
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return LyricsSyncDraft.fromMap(decoded);
    } catch (e) {
      AppLogger.warning(
        'Ignoring corrupted lyrics sync draft "$draftKey": ${e.runtimeType}',
        tag: 'LyricsSyncDraftService',
      );
      return null;
    }
  }

  /// Loads and validates a recoverable draft matching the expected document,
  /// track, user ownership, and line count.
  Future<LyricsSyncDraft?> recoverDraft({
    required String draftKey,
    String? expectedTrackId,
    String? expectedLyricsId,
    String? expectedUserId,
    int? expectedLineCount,
  }) async {
    final draft = await loadDraft(draftKey);
    if (draft == null) return null;
    final valid = validateDraft(
      draft,
      expectedTrackId: expectedTrackId,
      expectedLyricsId: expectedLyricsId,
      expectedUserId: expectedUserId,
      expectedLineCount: expectedLineCount,
    );
    return valid ? draft : null;
  }

  /// Deletes the local draft for [draftKey] (e.g. after successful backend save
  /// or user discard).
  Future<void> deleteDraft(String draftKey) async {
    if (draftKey.trim().isEmpty) return;
    if (_isHeadlessTestWithoutExplicitPath || kIsWeb) return;

    final completer = Completer<void>();
    _writeChain = _writeChain.then((_) async {
      try {
        final file = await _resolveDraftFile(draftKey);
        if (file != null && await file.exists()) {
          await file.delete();
        }
      } catch (e) {
        AppLogger.warning(
          'Failed to delete lyrics sync draft "$draftKey": ${e.runtimeType}',
          tag: 'LyricsSyncDraftService',
        );
      } finally {
        completer.complete();
      }
    });
    return completer.future;
  }

  /// Removes expired or corrupted drafts older than [maxAge].
  Future<int> clearObsoleteDrafts({
    Duration maxAge = const Duration(days: 14),
  }) async {
    if (_isHeadlessTestWithoutExplicitPath || kIsWeb) return 0;
    final dirPath = await _resolveDirectoryPath();
    if (dirPath == null) return 0;
    final dir = Directory(dirPath);
    if (!await dir.exists()) return 0;

    final cutoff = DateTime.now().toUtc().subtract(maxAge);
    var removed = 0;
    await for (final entity in dir.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      try {
        final raw = await entity.readAsString();
        final decoded = jsonDecode(raw);
        final draft = decoded is Map<String, dynamic>
            ? LyricsSyncDraft.fromMap(decoded)
            : null;
        if (draft == null || draft.modifiedAt.isBefore(cutoff)) {
          await entity.delete();
          removed++;
        }
      } catch (_) {
        try {
          await entity.delete();
          removed++;
        } catch (_) {}
      }
    }
    return removed;
  }

  Future<File?> _resolveDraftFile(String draftKey) async {
    final dirPath = await _resolveDirectoryPath();
    if (dirPath == null || dirPath.trim().isEmpty) return null;
    final sanitized = draftKey.trim().replaceAll(_safeKeyPattern, '_');
    return File('$dirPath${Platform.pathSeparator}$sanitized.json');
  }

  Future<String?> _resolveDirectoryPath() async {
    if (_explicitStorageDirectoryPath != null) {
      return _explicitStorageDirectoryPath;
    }
    if (_cachedDirectoryPath != null) return _cachedDirectoryPath;
    try {
      final gw = _gateway ?? LocalMusicPlatformChannel();
      final basePath = await gw.getStorageDirectory();
      if (basePath != null && basePath.trim().isNotEmpty) {
        _cachedDirectoryPath =
            '${basePath.trim()}${Platform.pathSeparator}$_subDirectoryName';
        return _cachedDirectoryPath;
      }
    } catch (_) {}
    _cachedDirectoryPath =
        '${Directory.systemTemp.path}${Platform.pathSeparator}cadence_ai_$_subDirectoryName';
    return _cachedDirectoryPath;
  }
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}
