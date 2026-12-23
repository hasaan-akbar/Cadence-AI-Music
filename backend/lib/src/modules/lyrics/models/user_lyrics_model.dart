/// A single synchronized lyric line with optional start/end timestamps (ms).
class UserLyricsSyncedLine {
  const UserLyricsSyncedLine({
    required this.lineIndex,
    required this.text,
    required this.startTimeMs,
    this.endTimeMs,
    this.transliteratedText,
  });

  final int lineIndex;
  final String text;
  final int startTimeMs;
  final int? endTimeMs;
  final String? transliteratedText;

  factory UserLyricsSyncedLine.fromMap(Map<String, dynamic> map) {
    final start = _asInt(map['startTimeMs'] ?? map['start_time_ms']) ?? 0;
    final end = _asInt(map['endTimeMs'] ?? map['end_time_ms']);
    return UserLyricsSyncedLine(
      lineIndex: _asInt(map['lineIndex'] ?? map['line_index']) ?? 0,
      text: (map['text'] as String?) ?? '',
      startTimeMs: start < 0 ? 0 : start,
      endTimeMs: end != null && end >= start ? end : null,
      transliteratedText:
          (map['transliteratedText'] ?? map['transliterated_text']) as String?,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'lineIndex': lineIndex,
    'text': text,
    'startTimeMs': startTimeMs,
    if (endTimeMs != null) 'endTimeMs': endTimeMs,
    if (transliteratedText != null) 'transliteratedText': transliteratedText,
  };

  Map<String, dynamic> toApiJson() => <String, dynamic>{
    'line_index': lineIndex,
    'text': text,
    'start_time_ms': startTimeMs,
    'end_time_ms': endTimeMs,
    'transliterated_text': transliteratedText,
  };
}

/// Persistent personal lyrics document stored in MongoDB `user_lyrics`.
class UserLyricsRecord {
  const UserLyricsRecord({
    required this.lyricsId,
    required this.userId,
    required this.title,
    this.artist = '',
    this.album = '',
    required this.lyricsText,
    required this.originalLyricsText,
    this.transliteratedLyricsText,
    this.languageCode = 'en',
    this.nativeLanguageName = 'English',
    this.script = 'Latin',
    this.textDirection = 'ltr',
    this.romanization,
    this.lyricsSource = 'user_created',
    this.isAiGenerated = false,
    this.isUserCreated = true,
    this.isEdited = false,
    this.isFavorite = false,
    this.tags = const <String>[],
    this.syncedLines = const <UserLyricsSyncedLine>[],
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
  });

  final String lyricsId;
  final String userId;
  final String title;
  final String artist;
  final String album;
  final String lyricsText;
  final String originalLyricsText;
  final String? transliteratedLyricsText;
  final String languageCode;
  final String nativeLanguageName;
  final String script;
  final String textDirection;
  final String? romanization;
  final String lyricsSource;
  final bool isAiGenerated;
  final bool isUserCreated;
  final bool isEdited;
  final bool isFavorite;
  final List<String> tags;
  final List<UserLyricsSyncedLine> syncedLines;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;

  factory UserLyricsRecord.fromMap(Map<String, dynamic> map) {
    final rawTags = map['tags'];
    final tags = rawTags is List
        ? rawTags
              .whereType<String>()
              .map((t) => t.trim())
              .where((t) => t.isNotEmpty)
              .toList(growable: false)
        : const <String>[];

    final rawSynced = map['syncedLines'] ?? map['synced_lines'];
    final syncedLines = rawSynced is List
        ? rawSynced
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (entry) => UserLyricsSyncedLine.fromMap(
                  Map<String, dynamic>.from(entry),
                ),
              )
              .toList(growable: false)
        : const <UserLyricsSyncedLine>[];

    final lyricsText = (map['lyricsText'] ?? map['lyrics_text']) as String? ?? '';
    final originalLyricsText =
        (map['originalLyricsText'] ?? map['original_lyrics_text']) as String? ??
        lyricsText;

    return UserLyricsRecord(
      lyricsId: (map['lyricsId'] ?? map['id']) as String? ?? '',
      userId: (map['userId'] ?? map['user_id']) as String? ?? '',
      title: (map['title'] as String?) ?? '',
      artist: (map['artist'] as String?) ?? '',
      album: (map['album'] as String?) ?? '',
      lyricsText: lyricsText,
      originalLyricsText: originalLyricsText,
      transliteratedLyricsText:
          (map['transliteratedLyricsText'] ??
                  map['transliterated_lyrics_text'])
              as String?,
      languageCode:
          (map['languageCode'] ?? map['language_code']) as String? ?? 'en',
      nativeLanguageName:
          (map['nativeLanguageName'] ?? map['native_language_name'])
              as String? ??
          'English',
      script: (map['script'] as String?) ?? 'Latin',
      textDirection:
          (map['textDirection'] ?? map['text_direction']) as String? ?? 'ltr',
      romanization: map['romanization'] as String?,
      lyricsSource:
          (map['lyricsSource'] ?? map['lyrics_source']) as String? ??
          'user_created',
      isAiGenerated:
          (map['isAiGenerated'] ?? map['is_ai_generated']) as bool? ?? false,
      isUserCreated:
          (map['isUserCreated'] ?? map['is_user_created']) as bool? ?? true,
      isEdited: (map['isEdited'] ?? map['is_edited']) as bool? ?? false,
      isFavorite: (map['isFavorite'] ?? map['is_favorite']) as bool? ?? false,
      tags: tags,
      syncedLines: syncedLines,
      createdAt: _asDateTime(map['createdAt'] ?? map['created_at']),
      updatedAt: _asDateTime(map['updatedAt'] ?? map['updated_at']),
      version: _asInt(map['version']) ?? 1,
    );
  }

  Map<String, dynamic> toMongoMap() => <String, dynamic>{
    'lyricsId': lyricsId,
    'userId': userId,
    'title': title,
    'artist': artist,
    'album': album,
    'lyricsText': lyricsText,
    'originalLyricsText': originalLyricsText,
    'transliteratedLyricsText': transliteratedLyricsText,
    'languageCode': languageCode,
    'nativeLanguageName': nativeLanguageName,
    'script': script,
    'textDirection': textDirection,
    'romanization': romanization,
    'lyricsSource': lyricsSource,
    'isAiGenerated': isAiGenerated,
    'isUserCreated': isUserCreated,
    'isEdited': isEdited,
    'isFavorite': isFavorite,
    'tags': tags,
    'syncedLines': syncedLines.map((l) => l.toMap()).toList(growable: false),
    'createdAt': createdAt.toUtc(),
    'updatedAt': updatedAt.toUtc(),
    'version': version,
  };

  Map<String, dynamic> toApiJson() => <String, dynamic>{
    'id': lyricsId,
    'user_id': userId,
    'title': title,
    'artist': artist,
    'album': album,
    'lyrics_text': lyricsText,
    'original_lyrics_text': originalLyricsText,
    'transliterated_lyrics_text': transliteratedLyricsText,
    'language_code': languageCode,
    'native_language_name': nativeLanguageName,
    'script': script,
    'text_direction': textDirection,
    'romanization': romanization,
    'lyrics_source': lyricsSource,
    'is_ai_generated': isAiGenerated,
    'is_user_created': isUserCreated,
    'is_edited': isEdited,
    'is_favorite': isFavorite,
    'tags': tags,
    'synced_lines': syncedLines
        .map((l) => l.toApiJson())
        .toList(growable: false),
    'has_synced_timestamps': syncedLines.isNotEmpty,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'version': version,
  };

  UserLyricsRecord copyWith({
    String? title,
    String? artist,
    String? album,
    String? lyricsText,
    String? originalLyricsText,
    Object? transliteratedLyricsText = _unset,
    String? languageCode,
    String? nativeLanguageName,
    String? script,
    String? textDirection,
    Object? romanization = _unset,
    String? lyricsSource,
    bool? isAiGenerated,
    bool? isUserCreated,
    bool? isEdited,
    bool? isFavorite,
    List<String>? tags,
    List<UserLyricsSyncedLine>? syncedLines,
    DateTime? updatedAt,
    int? version,
  }) {
    return UserLyricsRecord(
      lyricsId: lyricsId,
      userId: userId,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      lyricsText: lyricsText ?? this.lyricsText,
      originalLyricsText: originalLyricsText ?? this.originalLyricsText,
      transliteratedLyricsText: identical(transliteratedLyricsText, _unset)
          ? this.transliteratedLyricsText
          : transliteratedLyricsText as String?,
      languageCode: languageCode ?? this.languageCode,
      nativeLanguageName: nativeLanguageName ?? this.nativeLanguageName,
      script: script ?? this.script,
      textDirection: textDirection ?? this.textDirection,
      romanization: identical(romanization, _unset)
          ? this.romanization
          : romanization as String?,
      lyricsSource: lyricsSource ?? this.lyricsSource,
      isAiGenerated: isAiGenerated ?? this.isAiGenerated,
      isUserCreated: isUserCreated ?? this.isUserCreated,
      isEdited: isEdited ?? this.isEdited,
      isFavorite: isFavorite ?? this.isFavorite,
      tags: tags ?? this.tags,
      syncedLines: syncedLines ?? this.syncedLines,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
    );
  }
}

/// Paginated list result for a user's personal lyrics library.
class UserLyricsPageResult {
  const UserLyricsPageResult({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
  });

  final List<UserLyricsRecord> items;
  final int page;
  final int limit;
  final int total;

  bool get hasMore => (page * limit) < total;

  Map<String, dynamic> toApiJson() => <String, dynamic>{
    'items': items.map((e) => e.toApiJson()).toList(growable: false),
    'page': page,
    'limit': limit,
    'total': total,
    'has_more': hasMore,
  };
}

const Object _unset = Object();

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

DateTime _asDateTime(Object? value) {
  if (value is DateTime) return value.toUtc();
  if (value is String) {
    return DateTime.tryParse(value)?.toUtc() ?? DateTime.now().toUtc();
  }
  return DateTime.now().toUtc();
}
