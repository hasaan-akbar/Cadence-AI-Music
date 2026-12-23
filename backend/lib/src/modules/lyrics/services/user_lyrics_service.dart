import 'dart:math';

import '../../../shared/exceptions/api_exception.dart';
import '../models/user_lyrics_model.dart';
import '../repositories/user_lyrics_repository.dart';

/// Metadata for a Stage 4 supported language/script pair.
class _LanguageSpec {
  const _LanguageSpec({
    required this.code,
    required this.nativeName,
    required this.defaultScript,
    required this.supportedScripts,
    required this.scriptDirections,
  });

  final String code;
  final String nativeName;
  final String defaultScript;
  final Set<String> supportedScripts;
  final Map<String, String> scriptDirections;
}

/// Business logic, validation, copyright/storage policy, optimistic concurrency,
/// and Urdu/Roman Urdu + LRC preservation for personal user lyrics.
class UserLyricsService {
  UserLyricsService(this._repository, {String Function()? idGenerator})
    : _idGenerator = idGenerator ?? _defaultIdGenerator;

  final UserLyricsRepository _repository;
  final String Function() _idGenerator;

  static final Random _secureRandom = Random.secure();

  static String _defaultIdGenerator() {
    const chars = 'abcdef0123456789';
    final buffer = StringBuffer('uly_');
    for (var i = 0; i < 20; i++) {
      buffer.write(chars[_secureRandom.nextInt(chars.length)]);
    }
    return buffer.toString();
  }

  static const int maxTitleLength = 150;
  static const int maxArtistLength = 120;
  static const int maxAlbumLength = 120;
  static const int maxLyricsLength = 50000;
  static const int maxTagCount = 10;
  static const int maxTagLength = 30;
  static const int maxPageLimit = 50;
  static const int defaultPageLimit = 20;

  static final RegExp _validIdPattern = RegExp(r'^[a-zA-Z0-9_-]{4,64}$');
  static final RegExp _lrcLinePattern = RegExp(
    r'^\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]\s*(.*)$',
  );

  static const Set<String> _allowedSources = <String>{
    'user_created',
    'ai_generated',
    'user_edited',
  };

  static const Set<String> _restrictedThirdPartySources = <String>{
    'lrclib',
    'musixmatch',
    'external_provider',
    'third_party',
    'provider_retrieved',
    'retrieved',
  };

  static const Set<String> _allowedRomanizations = <String>{
    'cadence_standard',
    'phonetic_simple',
  };

  static const Set<String> _allowedSortModes = <String>{
    'updated_desc',
    'updated_asc',
    'created_desc',
    'created_asc',
    'title_asc',
    'title_desc',
  };

  static const Map<String, _LanguageSpec> _languages = <String, _LanguageSpec>{
    'en': _LanguageSpec(
      code: 'en',
      nativeName: 'English',
      defaultScript: 'Latin',
      supportedScripts: <String>{'Latin'},
      scriptDirections: <String, String>{'Latin': 'ltr'},
    ),
    'ur': _LanguageSpec(
      code: 'ur',
      nativeName: 'اردو',
      defaultScript: 'Urdu',
      supportedScripts: <String>{'Urdu', 'Roman Urdu', 'Latin'},
      scriptDirections: <String, String>{
        'Urdu': 'rtl',
        'Roman Urdu': 'ltr',
        'Latin': 'ltr',
      },
    ),
    'hi': _LanguageSpec(
      code: 'hi',
      nativeName: 'हिन्दी',
      defaultScript: 'Devanagari',
      supportedScripts: <String>{'Devanagari'},
      scriptDirections: <String, String>{'Devanagari': 'ltr'},
    ),
    'ar': _LanguageSpec(
      code: 'ar',
      nativeName: 'العربية',
      defaultScript: 'Arabic',
      supportedScripts: <String>{'Arabic'},
      scriptDirections: <String, String>{'Arabic': 'rtl'},
    ),
    'pa': _LanguageSpec(
      code: 'pa',
      nativeName: 'ਪੰਜਾਬੀ / پنجابی',
      defaultScript: 'Gurmukhi',
      supportedScripts: <String>{'Gurmukhi', 'Shahmukhi'},
      scriptDirections: <String, String>{
        'Gurmukhi': 'ltr',
        'Shahmukhi': 'rtl',
      },
    ),
    'es': _LanguageSpec(
      code: 'es',
      nativeName: 'Español',
      defaultScript: 'Latin',
      supportedScripts: <String>{'Latin'},
      scriptDirections: <String, String>{'Latin': 'ltr'},
    ),
    'fr': _LanguageSpec(
      code: 'fr',
      nativeName: 'Français',
      defaultScript: 'Latin',
      supportedScripts: <String>{'Latin'},
      scriptDirections: <String, String>{'Latin': 'ltr'},
    ),
    'de': _LanguageSpec(
      code: 'de',
      nativeName: 'Deutsch',
      defaultScript: 'Latin',
      supportedScripts: <String>{'Latin'},
      scriptDirections: <String, String>{'Latin': 'ltr'},
    ),
    'tr': _LanguageSpec(
      code: 'tr',
      nativeName: 'Türkçe',
      defaultScript: 'Latin',
      supportedScripts: <String>{'Latin'},
      scriptDirections: <String, String>{'Latin': 'ltr'},
    ),
    'pt': _LanguageSpec(
      code: 'pt',
      nativeName: 'Português',
      defaultScript: 'Latin',
      supportedScripts: <String>{'Latin'},
      scriptDirections: <String, String>{'Latin': 'ltr'},
    ),
  };

  /// `POST /api/v1/lyrics` — creates a new user-owned lyrics document.
  Future<Map<String, dynamic>> createUserLyrics({
    required String userId,
    required Map<String, dynamic> body,
  }) async {
    _enforceStoragePolicy(body);

    final title = _validateTitle(body['title']);
    final artist = _validateOptionalString(
      body['artist'],
      fieldName: 'artist',
      maxLength: maxArtistLength,
    );
    final album = _validateOptionalString(
      body['album'],
      fieldName: 'album',
      maxLength: maxAlbumLength,
    );
    final lyricsText = _validateLyricsText(
      body['lyrics_text'] ?? body['lyricsText'],
    );
    final rawOriginal =
        body['original_lyrics_text'] ?? body['originalLyricsText'];
    final originalLyricsText = rawOriginal is String && rawOriginal.isNotEmpty
        ? _validateLyricsText(rawOriginal, fieldName: 'original_lyrics_text')
        : lyricsText;

    final transliterated = _validateOptionalLyricsText(
      body['transliterated_lyrics_text'] ?? body['transliteratedLyricsText'],
      fieldName: 'transliterated_lyrics_text',
    );

    final langMeta = _validateLanguageAndScript(
      languageCodeRaw: body['language_code'] ?? body['languageCode'],
      scriptRaw: body['script'],
      textDirectionRaw: body['text_direction'] ?? body['textDirection'],
      nativeNameRaw:
          body['native_language_name'] ?? body['nativeLanguageName'],
    );

    final romanization = _validateRomanization(body['romanization']);
    final source = _validateAllowedSource(
      body['lyrics_source'] ?? body['lyricsSource'],
    );
    final isAiGenerated = source == 'ai_generated';
    final isUserCreated = source == 'user_created';
    final isEdited =
        source == 'user_edited' ||
        ((body['is_edited'] ?? body['isEdited']) == true);
    final isFavorite = (body['is_favorite'] ?? body['isFavorite']) == true;
    final tags = _validateTags(body['tags']);
    final syncedLines = _resolveSyncedLines(
      rawSynced: body['synced_lines'] ?? body['syncedLines'],
      lyricsText: lyricsText,
    );

    final now = DateTime.now().toUtc();
    final record = UserLyricsRecord(
      lyricsId: _idGenerator(),
      userId: userId,
      title: title,
      artist: artist,
      album: album,
      lyricsText: lyricsText,
      originalLyricsText: originalLyricsText,
      transliteratedLyricsText: transliterated,
      languageCode: langMeta.code,
      nativeLanguageName: langMeta.nativeName,
      script: langMeta.script,
      textDirection: langMeta.direction,
      romanization: transliterated != null
          ? (romanization ?? 'cadence_standard')
          : romanization,
      lyricsSource: source,
      isAiGenerated: isAiGenerated,
      isUserCreated: isUserCreated,
      isEdited: isEdited,
      isFavorite: isFavorite,
      tags: tags,
      syncedLines: syncedLines,
      createdAt: now,
      updatedAt: now,
      version: 1,
    );

    final created = await _repository.create(record);
    return created.toApiJson();
  }

  /// `GET /api/v1/lyrics` — lists the authenticated user's personal lyrics.
  Future<Map<String, dynamic>> listUserLyrics({
    required String userId,
    String? pageRaw,
    String? limitRaw,
    String? search,
    String? sortRaw,
    String? favoritesOnlyRaw,
  }) async {
    final page = _parsePositiveInt(pageRaw, fieldName: 'page', fallback: 1);
    final limit = _parsePositiveInt(
      limitRaw,
      fieldName: 'limit',
      fallback: defaultPageLimit,
      max: maxPageLimit,
    );

    final sort = (sortRaw == null || sortRaw.trim().isEmpty)
        ? 'updated_desc'
        : sortRaw.trim().toLowerCase();
    if (!_allowedSortModes.contains(sort)) {
      throw BadRequestException(
        'Invalid sort parameter "$sort". Allowed values: ${_allowedSortModes.join(', ')}.',
      );
    }

    final trimmedSearch = search?.trim();
    if (trimmedSearch != null && trimmedSearch.length > 100) {
      throw const BadRequestException(
        'search query must be 100 characters or fewer.',
      );
    }

    final favoritesOnly =
        favoritesOnlyRaw?.trim().toLowerCase() == 'true' ||
        favoritesOnlyRaw?.trim() == '1';

    final result = await _repository.listByUser(
      userId: userId,
      page: page,
      limit: limit,
      search: trimmedSearch,
      sort: sort,
      favoritesOnly: favoritesOnly,
    );
    return result.toApiJson();
  }

  /// `GET /api/v1/lyrics/:id` — fetches a single document owned by [userId].
  Future<Map<String, dynamic>> getUserLyricsById({
    required String userId,
    required String lyricsId,
  }) async {
    _validateLyricsId(lyricsId);
    final record = await _repository.findByIdForUser(
      lyricsId: lyricsId,
      userId: userId,
    );
    if (record == null) {
      throw const NotFoundException('Saved lyrics document was not found.');
    }
    return record.toApiJson();
  }

  /// `PUT /api/v1/lyrics/:id` — updates an owned lyrics document with optional
  /// optimistic concurrency (`version`).
  Future<Map<String, dynamic>> updateUserLyrics({
    required String userId,
    required String lyricsId,
    required Map<String, dynamic> body,
  }) async {
    _validateLyricsId(lyricsId);
    _enforceStoragePolicy(body);

    final existing = await _repository.findByIdForUser(
      lyricsId: lyricsId,
      userId: userId,
    );
    if (existing == null) {
      throw const NotFoundException('Saved lyrics document was not found.');
    }

    final expectedVersionRaw = body['version'];
    int? expectedVersion;
    if (expectedVersionRaw != null) {
      if (expectedVersionRaw is! int || expectedVersionRaw < 1) {
        throw const BadRequestException(
          'version must be a positive integer for optimistic concurrency.',
        );
      }
      expectedVersion = expectedVersionRaw;
      if (expectedVersion != existing.version) {
        throw const ConflictException(
          'This lyrics document was modified in another session. Reload the latest version before saving.',
          code: 'version_conflict',
        );
      }
    }

    final title = body.containsKey('title')
        ? _validateTitle(body['title'])
        : existing.title;
    final artist = body.containsKey('artist')
        ? _validateOptionalString(
            body['artist'],
            fieldName: 'artist',
            maxLength: maxArtistLength,
          )
        : existing.artist;
    final album = body.containsKey('album')
        ? _validateOptionalString(
            body['album'],
            fieldName: 'album',
            maxLength: maxAlbumLength,
          )
        : existing.album;

    final hasLyricsUpdate =
        body.containsKey('lyrics_text') || body.containsKey('lyricsText');
    final lyricsText = hasLyricsUpdate
        ? _validateLyricsText(body['lyrics_text'] ?? body['lyricsText'])
        : existing.lyricsText;

    // Preserve original_lyrics_text unless explicitly replaced by a primary text
    // edit. Editing transliterated_lyrics_text alone MUST NOT overwrite
    // original_lyrics_text (e.g., original Urdu stays intact when Roman Urdu is edited).
    final originalLyricsText = existing.originalLyricsText;

    final hasTransliteratedUpdate =
        body.containsKey('transliterated_lyrics_text') ||
        body.containsKey('transliteratedLyricsText');
    final transliteratedLyricsText = hasTransliteratedUpdate
        ? _validateOptionalLyricsText(
            body['transliterated_lyrics_text'] ??
                body['transliteratedLyricsText'],
            fieldName: 'transliterated_lyrics_text',
          )
        : existing.transliteratedLyricsText;

    final langMeta =
        (body.containsKey('language_code') ||
            body.containsKey('languageCode') ||
            body.containsKey('script') ||
            body.containsKey('text_direction') ||
            body.containsKey('textDirection'))
        ? _validateLanguageAndScript(
            languageCodeRaw:
                body['language_code'] ??
                body['languageCode'] ??
                existing.languageCode,
            scriptRaw: body['script'] ?? existing.script,
            textDirectionRaw:
                body['text_direction'] ??
                body['textDirection'] ??
                existing.textDirection,
            nativeNameRaw:
                body['native_language_name'] ??
                body['nativeLanguageName'] ??
                existing.nativeLanguageName,
          )
        : _ResolvedLanguage(
            code: existing.languageCode,
            nativeName: existing.nativeLanguageName,
            script: existing.script,
            direction: existing.textDirection,
          );

    final romanization = body.containsKey('romanization')
        ? _validateRomanization(body['romanization'])
        : existing.romanization;

    final tags = body.containsKey('tags')
        ? _validateTags(body['tags'])
        : existing.tags;

    final isFavorite =
        (body.containsKey('is_favorite') || body.containsKey('isFavorite'))
        ? (body['is_favorite'] ?? body['isFavorite']) == true
        : existing.isFavorite;

    final hasSyncedUpdate =
        body.containsKey('synced_lines') || body.containsKey('syncedLines');
    final syncedLines = hasSyncedUpdate || hasLyricsUpdate
        ? _resolveSyncedLines(
            rawSynced: hasSyncedUpdate
                ? (body['synced_lines'] ?? body['syncedLines'])
                : null,
            lyricsText: lyricsText,
            fallbackLines: existing.syncedLines,
          )
        : existing.syncedLines;

    final updated = existing.copyWith(
      title: title,
      artist: artist,
      album: album,
      lyricsText: lyricsText,
      originalLyricsText: originalLyricsText,
      transliteratedLyricsText: transliteratedLyricsText,
      languageCode: langMeta.code,
      nativeLanguageName: langMeta.nativeName,
      script: langMeta.script,
      textDirection: langMeta.direction,
      romanization: transliteratedLyricsText != null
          ? (romanization ?? 'cadence_standard')
          : romanization,
      isEdited: true,
      isFavorite: isFavorite,
      tags: tags,
      syncedLines: syncedLines,
      updatedAt: DateTime.now().toUtc(),
      version: existing.version + 1,
    );

    final outcome = await _repository.updateForUser(
      updatedRecord: updated,
      expectedVersion: expectedVersion ?? existing.version,
    );

    if (outcome.status == UserLyricsUpdateStatus.notFound) {
      throw const NotFoundException('Saved lyrics document was not found.');
    }
    if (outcome.status == UserLyricsUpdateStatus.versionConflict) {
      throw const ConflictException(
        'This lyrics document was modified in another session. Reload the latest version before saving.',
        code: 'version_conflict',
      );
    }

    return outcome.record!.toApiJson();
  }

  /// `DELETE /api/v1/lyrics/:id` — deletes an owned lyrics document.
  Future<Map<String, dynamic>> deleteUserLyrics({
    required String userId,
    required String lyricsId,
  }) async {
    _validateLyricsId(lyricsId);
    final deleted = await _repository.deleteForUser(
      lyricsId: lyricsId,
      userId: userId,
    );
    if (!deleted) {
      throw const NotFoundException('Saved lyrics document was not found.');
    }
    return <String, dynamic>{'id': lyricsId, 'deleted': true};
  }

  /// `PATCH /api/v1/lyrics/:id/favorite` — updates the favorite flag.
  Future<Map<String, dynamic>> updateFavoriteStatus({
    required String userId,
    required String lyricsId,
    required Map<String, dynamic> body,
  }) async {
    _validateLyricsId(lyricsId);
    final rawFavorite = body['is_favorite'] ?? body['isFavorite'];
    if (rawFavorite is! bool) {
      throw const BadRequestException(
        'is_favorite must be a boolean value (true or false).',
      );
    }

    final updated = await _repository.updateFavoriteForUser(
      lyricsId: lyricsId,
      userId: userId,
      isFavorite: rawFavorite,
      updatedAt: DateTime.now().toUtc(),
    );
    if (updated == null) {
      throw const NotFoundException('Saved lyrics document was not found.');
    }
    return updated.toApiJson();
  }

  // ---------------------------------------------------------------------------
  // Validation & Policy Helpers
  // ---------------------------------------------------------------------------

  void _enforceStoragePolicy(Map<String, dynamic> body) {
    final allowsPersistence =
        body['allows_persistence'] ?? body['allowsPersistence'];
    if (allowsPersistence == false) {
      throw const ForbiddenException.withCode(
        'Saving third-party retrieved lyrics is not permitted under provider licensing restrictions.',
        code: 'lyrics_persistence_not_permitted',
      );
    }

    final rawSource = (body['lyrics_source'] ?? body['lyricsSource'])
        ?.toString()
        .trim()
        .toLowerCase();
    final rawProvider = (body['provider'] ?? body['provider_name'])
        ?.toString()
        .trim()
        .toLowerCase();

    if ((rawSource != null &&
            _restrictedThirdPartySources.contains(rawSource)) ||
        (rawProvider != null &&
            _restrictedThirdPartySources.contains(rawProvider))) {
      throw const ForbiddenException.withCode(
        'Third-party lyrics from external providers (such as LRCLIB or Musixmatch) cannot be saved to your personal library due to copyright and licensing restrictions.',
        code: 'lyrics_persistence_not_permitted',
      );
    }
  }

  String _validateAllowedSource(Object? rawSource) {
    if (rawSource == null) return 'user_created';
    if (rawSource is! String || rawSource.trim().isEmpty) {
      throw const BadRequestException('lyrics_source must be a valid string.');
    }
    final normalized = rawSource.trim().toLowerCase();
    if (_restrictedThirdPartySources.contains(normalized)) {
      throw const ForbiddenException.withCode(
        'Third-party lyrics from external providers cannot be saved to your personal library due to copyright and licensing restrictions.',
        code: 'lyrics_persistence_not_permitted',
      );
    }
    if (!_allowedSources.contains(normalized)) {
      throw BadRequestException(
        'Unsupported lyrics_source "$normalized". Allowed values: ${_allowedSources.join(', ')}.',
      );
    }
    return normalized;
  }

  void _validateLyricsId(String lyricsId) {
    final trimmed = lyricsId.trim();
    if (trimmed.isEmpty || !_validIdPattern.hasMatch(trimmed)) {
      throw const BadRequestException('Invalid lyrics document ID.');
    }
  }

  String _validateTitle(Object? raw) {
    if (raw is! String) {
      throw const BadRequestException('title is required.');
    }
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const BadRequestException('title cannot be empty.');
    }
    if (trimmed.length > maxTitleLength) {
      throw const BadRequestException(
        'title must be $maxTitleLength characters or fewer.',
      );
    }
    return trimmed;
  }

  String _validateOptionalString(
    Object? raw, {
    required String fieldName,
    required int maxLength,
  }) {
    if (raw == null) return '';
    if (raw is! String) {
      throw BadRequestException('$fieldName must be a string.');
    }
    final trimmed = raw.trim();
    if (trimmed.length > maxLength) {
      throw BadRequestException(
        '$fieldName must be $maxLength characters or fewer.',
      );
    }
    return trimmed;
  }

  String _validateLyricsText(Object? raw, {String fieldName = 'lyrics_text'}) {
    if (raw is! String) {
      throw BadRequestException('$fieldName is required.');
    }
    if (raw.trim().isEmpty) {
      throw BadRequestException('$fieldName cannot be empty.');
    }
    if (raw.length > maxLyricsLength) {
      throw BadRequestException(
        '$fieldName exceeds the maximum allowed length of $maxLyricsLength characters.',
      );
    }
    return raw;
  }

  String? _validateOptionalLyricsText(Object? raw, {required String fieldName}) {
    if (raw == null) return null;
    if (raw is! String) {
      throw BadRequestException('$fieldName must be a string.');
    }
    if (raw.trim().isEmpty) return null;
    if (raw.length > maxLyricsLength) {
      throw BadRequestException(
        '$fieldName exceeds the maximum allowed length of $maxLyricsLength characters.',
      );
    }
    return raw;
  }

  _ResolvedLanguage _validateLanguageAndScript({
    required Object? languageCodeRaw,
    required Object? scriptRaw,
    required Object? textDirectionRaw,
    required Object? nativeNameRaw,
  }) {
    final code = (languageCodeRaw is String && languageCodeRaw.trim().isNotEmpty)
        ? languageCodeRaw.trim().toLowerCase()
        : 'en';
    final spec = _languages[code];
    if (spec == null) {
      throw BadRequestException(
        'Unsupported language_code "$code". Supported codes: ${_languages.keys.join(', ')}.',
      );
    }

    final script = (scriptRaw is String && scriptRaw.trim().isNotEmpty)
        ? scriptRaw.trim()
        : spec.defaultScript;
    if (!spec.supportedScripts.contains(script)) {
      throw BadRequestException(
        'Unsupported script "$script" for language "$code". Supported scripts: ${spec.supportedScripts.join(', ')}.',
      );
    }

    final expectedDirection = spec.scriptDirections[script] ?? 'ltr';
    final direction =
        (textDirectionRaw is String && textDirectionRaw.trim().isNotEmpty)
        ? textDirectionRaw.trim().toLowerCase()
        : expectedDirection;
    if (direction != 'ltr' && direction != 'rtl') {
      throw const BadRequestException('text_direction must be "ltr" or "rtl".');
    }

    final nativeName =
        (nativeNameRaw is String && nativeNameRaw.trim().isNotEmpty)
        ? nativeNameRaw.trim()
        : spec.nativeName;

    return _ResolvedLanguage(
      code: code,
      nativeName: nativeName,
      script: script,
      direction: direction,
    );
  }

  String? _validateRomanization(Object? raw) {
    if (raw == null) return null;
    if (raw is! String) {
      throw const BadRequestException('romanization must be a string.');
    }
    final normalized = raw.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    if (!_allowedRomanizations.contains(normalized)) {
      throw BadRequestException(
        'Unsupported romanization "$normalized". Allowed values: ${_allowedRomanizations.join(', ')}.',
      );
    }
    return normalized;
  }

  List<String> _validateTags(Object? raw) {
    if (raw == null) return const <String>[];
    if (raw is! List) {
      throw const BadRequestException('tags must be an array of strings.');
    }
    final result = <String>[];
    final seen = <String>{};
    for (final entry in raw) {
      if (entry is! String) {
        throw const BadRequestException('Every tag must be a string.');
      }
      final trimmed = entry.trim();
      if (trimmed.isEmpty) continue;
      if (trimmed.length > maxTagLength) {
        throw const BadRequestException(
          'Each tag must be $maxTagLength characters or fewer.',
        );
      }
      final key = trimmed.toLowerCase();
      if (seen.add(key)) {
        result.add(trimmed);
      }
      if (result.length > maxTagCount) {
        throw const BadRequestException(
          'A maximum of $maxTagCount tags is allowed.',
        );
      }
    }
    return result;
  }

  List<UserLyricsSyncedLine> _resolveSyncedLines({
    required Object? rawSynced,
    required String lyricsText,
    List<UserLyricsSyncedLine> fallbackLines = const <UserLyricsSyncedLine>[],
  }) {
    if (rawSynced != null) {
      if (rawSynced is! List) {
        throw const BadRequestException('synced_lines must be an array.');
      }
      final parsed = <UserLyricsSyncedLine>[];
      for (var i = 0; i < rawSynced.length; i++) {
        final item = rawSynced[i];
        if (item is! Map<dynamic, dynamic>) {
          throw const BadRequestException(
            'Each synced_lines entry must be an object.',
          );
        }
        final map = Map<String, dynamic>.from(item);
        final start = map['start_time_ms'] ?? map['startTimeMs'];
        if (start is! int || start < 0) {
          throw const BadRequestException(
            'Each synced_lines entry must include a non-negative integer start_time_ms.',
          );
        }
        final end = map['end_time_ms'] ?? map['endTimeMs'];
        if (end != null && (end is! int || end < start)) {
          throw const BadRequestException(
            'synced_lines end_time_ms must be >= start_time_ms.',
          );
        }
        parsed.add(
          UserLyricsSyncedLine(
            lineIndex: i,
            text: (map['text'] as String?) ?? '',
            startTimeMs: start,
            endTimeMs: end as int?,
            transliteratedText:
                (map['transliterated_text'] ?? map['transliteratedText'])
                    as String?,
          ),
        );
      }
      return parsed;
    }

    // Automatically parse LRC timestamped lines if present in lyrics_text.
    final lrcParsed = _parseLrcLines(lyricsText);
    if (lrcParsed.isNotEmpty) {
      return lrcParsed;
    }
    return fallbackLines;
  }

  List<UserLyricsSyncedLine> _parseLrcLines(String text) {
    final lines = text.split('\n');
    final parsed = <UserLyricsSyncedLine>[];
    for (final rawLine in lines) {
      final match = _lrcLinePattern.firstMatch(rawLine.trimRight());
      if (match == null) continue;
      final minutes = int.tryParse(match.group(1) ?? '') ?? 0;
      final seconds = int.tryParse(match.group(2) ?? '') ?? 0;
      final fracRaw = match.group(3) ?? '0';
      final millis = switch (fracRaw.length) {
        1 => (int.tryParse(fracRaw) ?? 0) * 100,
        2 => (int.tryParse(fracRaw) ?? 0) * 10,
        _ => int.tryParse(fracRaw.substring(0, 3)) ?? 0,
      };
      final startMs = (minutes * 60 + seconds) * 1000 + millis;
      parsed.add(
        UserLyricsSyncedLine(
          lineIndex: parsed.length,
          text: match.group(4) ?? '',
          startTimeMs: startMs,
        ),
      );
    }
    return parsed;
  }

  int _parsePositiveInt(
    String? raw, {
    required String fieldName,
    required int fallback,
    int? max,
  }) {
    if (raw == null || raw.trim().isEmpty) return fallback;
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 1) {
      throw BadRequestException('$fieldName must be a positive integer.');
    }
    if (max != null && parsed > max) {
      return max;
    }
    return parsed;
  }
}

class _ResolvedLanguage {
  const _ResolvedLanguage({
    required this.code,
    required this.nativeName,
    required this.script,
    required this.direction,
  });

  final String code;
  final String nativeName;
  final String script;
  final String direction;
}
