import 'lyrics_generation_models.dart';

/// Synchronized LRC line preserved on a personal [UserLyricsModel].
class UserLyricsSyncedLineModel {
  const UserLyricsSyncedLineModel({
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

  factory UserLyricsSyncedLineModel.fromMap(Map<String, dynamic> map) {
    return UserLyricsSyncedLineModel(
      lineIndex: _parseInt(map['line_index'] ?? map['lineIndex']) ?? 0,
      text: (map['text'] as String?) ?? '',
      startTimeMs: _parseInt(map['start_time_ms'] ?? map['startTimeMs']) ?? 0,
      endTimeMs: _parseInt(map['end_time_ms'] ?? map['endTimeMs']),
      transliteratedText:
          (map['transliterated_text'] ?? map['transliteratedText']) as String?,
    );
  }

  Map<String, dynamic> toApiPayload() => <String, dynamic>{
    'line_index': lineIndex,
    'text': text,
    'start_time_ms': startTimeMs,
    if (endTimeMs != null) 'end_time_ms': endTimeMs,
    if (transliteratedText != null) 'transliterated_text': transliteratedText,
  };
}

/// Persistent personal lyrics document managed via `/api/v1/lyrics` and
/// stored in MongoDB Atlas (`user_lyrics`) by the Dart Shelf backend.
class UserLyricsModel {
  const UserLyricsModel({
    required this.id,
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
    this.syncedLines = const <UserLyricsSyncedLineModel>[],
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
  });

  final String id;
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
  final List<UserLyricsSyncedLineModel> syncedLines;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;

  bool get isRtl => textDirection.toLowerCase() == 'rtl';
  bool get hasTransliteration =>
      transliteratedLyricsText != null &&
      transliteratedLyricsText!.trim().isNotEmpty;
  bool get hasSyncedTimestamps => syncedLines.isNotEmpty;

  factory UserLyricsModel.fromMap(Map<String, dynamic> map) {
    final lyricsText = (map['lyrics_text'] ?? map['lyricsText']) as String? ?? '';
    final originalLyricsText =
        (map['original_lyrics_text'] ?? map['originalLyricsText']) as String? ??
        lyricsText;

    final rawTags = map['tags'];
    final tags = rawTags is List
        ? rawTags.whereType<String>().toList(growable: false)
        : const <String>[];

    final rawSynced = map['synced_lines'] ?? map['syncedLines'];
    final syncedLines = rawSynced is List
        ? rawSynced
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (entry) => UserLyricsSyncedLineModel.fromMap(
                  Map<String, dynamic>.from(entry),
                ),
              )
              .toList(growable: false)
        : const <UserLyricsSyncedLineModel>[];

    return UserLyricsModel(
      id: (map['id'] ?? map['lyricsId']) as String? ?? '',
      userId: (map['user_id'] ?? map['userId']) as String? ?? '',
      title: (map['title'] as String?) ?? '',
      artist: (map['artist'] as String?) ?? '',
      album: (map['album'] as String?) ?? '',
      lyricsText: lyricsText,
      originalLyricsText: originalLyricsText,
      transliteratedLyricsText:
          (map['transliterated_lyrics_text'] ??
                  map['transliteratedLyricsText'])
              as String?,
      languageCode:
          (map['language_code'] ?? map['languageCode']) as String? ?? 'en',
      nativeLanguageName:
          (map['native_language_name'] ?? map['nativeLanguageName'])
              as String? ??
          'English',
      script: (map['script'] as String?) ?? 'Latin',
      textDirection:
          (map['text_direction'] ?? map['textDirection']) as String? ?? 'ltr',
      romanization: map['romanization'] as String?,
      lyricsSource:
          (map['lyrics_source'] ?? map['lyricsSource']) as String? ??
          'user_created',
      isAiGenerated:
          (map['is_ai_generated'] ?? map['isAiGenerated']) as bool? ?? false,
      isUserCreated:
          (map['is_user_created'] ?? map['isUserCreated']) as bool? ?? true,
      isEdited: (map['is_edited'] ?? map['isEdited']) as bool? ?? false,
      isFavorite: (map['is_favorite'] ?? map['isFavorite']) as bool? ?? false,
      tags: tags,
      syncedLines: syncedLines,
      createdAt: _parseDate(map['created_at'] ?? map['createdAt']),
      updatedAt: _parseDate(map['updated_at'] ?? map['updatedAt']),
      version: _parseInt(map['version']) ?? 1,
    );
  }

  UserLyricsModel copyWith({
    String? title,
    String? artist,
    String? album,
    String? lyricsText,
    String? originalLyricsText,
    String? transliteratedLyricsText,
    String? languageCode,
    String? nativeLanguageName,
    String? script,
    String? textDirection,
    String? romanization,
    bool? isEdited,
    bool? isFavorite,
    List<String>? tags,
    List<UserLyricsSyncedLineModel>? syncedLines,
    DateTime? updatedAt,
    int? version,
  }) {
    return UserLyricsModel(
      id: id,
      userId: userId,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      album: album ?? this.album,
      lyricsText: lyricsText ?? this.lyricsText,
      originalLyricsText: originalLyricsText ?? this.originalLyricsText,
      transliteratedLyricsText:
          transliteratedLyricsText ?? this.transliteratedLyricsText,
      languageCode: languageCode ?? this.languageCode,
      nativeLanguageName: nativeLanguageName ?? this.nativeLanguageName,
      script: script ?? this.script,
      textDirection: textDirection ?? this.textDirection,
      romanization: romanization ?? this.romanization,
      lyricsSource: lyricsSource,
      isAiGenerated: isAiGenerated,
      isUserCreated: isUserCreated,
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

/// Request DTO for creating or updating a personal lyrics document.
class UserLyricsDraft {
  const UserLyricsDraft({
    required this.title,
    this.artist = '',
    this.album = '',
    required this.lyricsText,
    this.originalLyricsText,
    this.transliteratedLyricsText,
    this.languageCode = 'en',
    this.nativeLanguageName = 'English',
    this.script = 'Latin',
    this.textDirection = 'ltr',
    this.romanization,
    this.lyricsSource = 'user_created',
    this.isFavorite = false,
    this.tags = const <String>[],
    this.syncedLines = const <UserLyricsSyncedLineModel>[],
    this.version,
  });

  final String title;
  final String artist;
  final String album;
  final String lyricsText;
  final String? originalLyricsText;
  final String? transliteratedLyricsText;
  final String languageCode;
  final String nativeLanguageName;
  final String script;
  final String textDirection;
  final String? romanization;
  final String lyricsSource;
  final bool isFavorite;
  final List<String> tags;
  final List<UserLyricsSyncedLineModel> syncedLines;
  final int? version;

  /// Prefills an editor draft from an AI-generated result without saving it
  /// automatically.
  factory UserLyricsDraft.fromGenerated(
    LyricsGenerationResultModel result, {
    String? romanUrduText,
  }) {
    final text = result.lyrics ?? '';
    return UserLyricsDraft(
      title: (result.title?.trim().isNotEmpty == true)
          ? result.title!.trim()
          : 'Untitled AI Song',
      lyricsText: text,
      originalLyricsText: text,
      transliteratedLyricsText:
          (romanUrduText != null && romanUrduText.trim().isNotEmpty)
          ? romanUrduText
          : null,
      languageCode: result.languageCode,
      nativeLanguageName: result.nativeLanguageName ?? result.language,
      script: result.script,
      textDirection: result.textDirection,
      romanization: (romanUrduText != null && romanUrduText.trim().isNotEmpty)
          ? 'cadence_standard'
          : null,
      lyricsSource: 'ai_generated',
      tags: <String>[
        if (result.genre.trim().isNotEmpty) result.genre.trim(),
        if (result.mood.trim().isNotEmpty) result.mood.trim(),
      ],
    );
  }

  Map<String, dynamic> toApiPayload() => <String, dynamic>{
    'title': title.trim(),
    'artist': artist.trim(),
    'album': album.trim(),
    'lyrics_text': lyricsText,
    if (originalLyricsText != null && originalLyricsText!.trim().isNotEmpty)
      'original_lyrics_text': originalLyricsText,
    'transliterated_lyrics_text':
        (transliteratedLyricsText != null &&
            transliteratedLyricsText!.trim().isNotEmpty)
        ? transliteratedLyricsText
        : null,
    'language_code': languageCode,
    'native_language_name': nativeLanguageName,
    'script': script,
    'text_direction': textDirection,
    if (romanization != null && romanization!.trim().isNotEmpty)
      'romanization': romanization,
    'lyrics_source': lyricsSource,
    'is_favorite': isFavorite,
    'tags': tags,
    if (syncedLines.isNotEmpty)
      'synced_lines': syncedLines
          .map((l) => l.toApiPayload())
          .toList(growable: false),
    if (version != null) 'version': version,
  };
}

/// Paginated response for `GET /api/v1/lyrics`.
class UserLyricsPageModel {
  const UserLyricsPageModel({
    required this.items,
    required this.page,
    required this.limit,
    required this.total,
    required this.hasMore,
  });

  final List<UserLyricsModel> items;
  final int page;
  final int limit;
  final int total;
  final bool hasMore;

  factory UserLyricsPageModel.fromMap(Map<String, dynamic> map) {
    final rawItems = map['items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map<dynamic, dynamic>>()
              .map(
                (entry) =>
                    UserLyricsModel.fromMap(Map<String, dynamic>.from(entry)),
              )
              .toList(growable: false)
        : const <UserLyricsModel>[];
    final page = _parseInt(map['page']) ?? 1;
    final limit = _parseInt(map['limit']) ?? 20;
    final total = _parseInt(map['total']) ?? items.length;
    final hasMore = (map['has_more'] ?? map['hasMore']) as bool? ??
        ((page * limit) < total);
    return UserLyricsPageModel(
      items: items,
      page: page,
      limit: limit,
      total: total,
      hasMore: hasMore,
    );
  }
}

int? _parseInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}

DateTime _parseDate(Object? value) {
  if (value is DateTime) return value.toUtc();
  if (value is String) {
    return DateTime.tryParse(value)?.toUtc() ?? DateTime.now().toUtc();
  }
  return DateTime.now().toUtc();
}
