import '../../../shared/exceptions/api_exception.dart';

/// Optional playback context passed alongside a user's assistant prompt so the
/// AI assistant can ground answers in the currently playing track without
/// trusting client-side claims about ownership or permissions.
class AssistantPlaybackContextDto {
  const AssistantPlaybackContextDto({
    this.activeTrackId,
    this.activeTrackTitle,
    this.activeArtistName,
    this.activeAlbumTitle,
    this.activeLanguage,
    this.playbackStatus,
    this.queueTrackIds = const <String>[],
    this.recentTrackTitles = const <String>[],
    this.contextLabel,
    this.localTrackCount,
    this.localTrackSamples = const <String>[],
    this.onlineTrackCount,
    this.onlineGenres = const <String>[],
    this.onlineTrackSamples = const <String>[],
    this.savedPlaylistNames = const <String>[],
    this.favoriteTrackSamples = const <String>[],
  });

  final String? activeTrackId;
  final String? activeTrackTitle;
  final String? activeArtistName;
  final String? activeAlbumTitle;
  final String? activeLanguage;
  final String? playbackStatus;
  final List<String> queueTrackIds;
  final List<String> recentTrackTitles;
  final String? contextLabel;
  final int? localTrackCount;
  final List<String> localTrackSamples;
  final int? onlineTrackCount;
  final List<String> onlineGenres;
  final List<String> onlineTrackSamples;
  final List<String> savedPlaylistNames;
  final List<String> favoriteTrackSamples;

  factory AssistantPlaybackContextDto.fromJson(Map<String, dynamic> json) {
    return AssistantPlaybackContextDto(
      activeTrackId: _cleanOptional(json['activeTrackId'], maxLength: 120),
      activeTrackTitle: _cleanOptional(
        json['activeTrackTitle'],
        maxLength: 160,
      ),
      activeArtistName: _cleanOptional(
        json['activeArtistName'],
        maxLength: 160,
      ),
      activeAlbumTitle: _cleanOptional(
        json['activeAlbumTitle'],
        maxLength: 160,
      ),
      activeLanguage: _cleanOptional(json['activeLanguage'], maxLength: 32),
      playbackStatus: _cleanOptional(json['playbackStatus'], maxLength: 32),
      queueTrackIds: _cleanStringList(
        json['queueTrackIds'],
        maxItems: 20,
        maxLength: 120,
      ),
      recentTrackTitles: _cleanStringList(
        json['recentTrackTitles'],
        maxItems: 10,
        maxLength: 160,
      ),
      contextLabel: _cleanOptional(json['contextLabel'], maxLength: 120),
      localTrackCount: _cleanNonNegativeInt(json['localTrackCount']),
      localTrackSamples: _cleanStringList(
        json['localTrackSamples'],
        maxItems: 8,
        maxLength: 160,
      ),
      onlineTrackCount: _cleanNonNegativeInt(json['onlineTrackCount']),
      onlineGenres: _cleanStringList(
        json['onlineGenres'],
        maxItems: 8,
        maxLength: 48,
      ),
      onlineTrackSamples: _cleanStringList(
        json['onlineTrackSamples'],
        maxItems: 8,
        maxLength: 160,
      ),
      savedPlaylistNames: _cleanStringList(
        json['savedPlaylistNames'],
        maxItems: 10,
        maxLength: 120,
      ),
      favoriteTrackSamples: _cleanStringList(
        json['favoriteTrackSamples'],
        maxItems: 10,
        maxLength: 160,
      ),
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      if (activeTrackId != null) 'activeTrackId': activeTrackId,
      if (activeTrackTitle != null) 'activeTrackTitle': activeTrackTitle,
      if (activeArtistName != null) 'activeArtistName': activeArtistName,
      if (activeAlbumTitle != null) 'activeAlbumTitle': activeAlbumTitle,
      if (activeLanguage != null) 'activeLanguage': activeLanguage,
      if (playbackStatus != null) 'playbackStatus': playbackStatus,
      if (queueTrackIds.isNotEmpty) 'queueTrackIds': queueTrackIds,
      if (recentTrackTitles.isNotEmpty) 'recentTrackTitles': recentTrackTitles,
      if (contextLabel != null) 'contextLabel': contextLabel,
      if (localTrackCount != null) 'localTrackCount': localTrackCount,
      if (localTrackSamples.isNotEmpty) 'localTrackSamples': localTrackSamples,
      if (onlineTrackCount != null) 'onlineTrackCount': onlineTrackCount,
      if (onlineGenres.isNotEmpty) 'onlineGenres': onlineGenres,
      if (onlineTrackSamples.isNotEmpty)
        'onlineTrackSamples': onlineTrackSamples,
      if (savedPlaylistNames.isNotEmpty)
        'savedPlaylistNames': savedPlaylistNames,
      if (favoriteTrackSamples.isNotEmpty)
        'favoriteTrackSamples': favoriteTrackSamples,
    };
  }

  static int? _cleanNonNegativeInt(Object? raw) {
    if (raw is! num) return null;
    final val = raw.toInt();
    return val < 0 ? 0 : val;
  }

  static List<String> _cleanStringList(
    Object? raw, {
    required int maxItems,
    required int maxLength,
  }) {
    if (raw is! List) return const <String>[];
    final items = <String>[];
    for (final entry in raw) {
      final cleaned = _cleanOptional(entry, maxLength: maxLength);
      if (cleaned != null && !items.contains(cleaned)) {
        items.add(cleaned);
        if (items.length >= maxItems) break;
      }
    }
    return List<String>.unmodifiable(items);
  }

  static String? _cleanOptional(Object? raw, {required int maxLength}) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.length > maxLength) {
      return trimmed.substring(0, maxLength);
    }
    return trimmed;
  }
}

/// Validated request DTO for `POST /api/v1/assistant/messages`
/// (SRS §6.5, §11.2, BR-011).
class SendAssistantMessageDto {
  const SendAssistantMessageDto({
    required this.prompt,
    this.conversationId,
    this.idempotencyKey,
    this.context,
  });

  final String prompt;
  final String? conversationId;
  final String? idempotencyKey;
  final AssistantPlaybackContextDto? context;

  static final RegExp _safeIdPattern = RegExp(r'^[a-zA-Z0-9_-]{1,120}$');

  factory SendAssistantMessageDto.fromJson(
    Map<String, dynamic> json, {
    int maxPromptLength = 1000,
  }) {
    final rawPrompt = json['prompt'];
    if (rawPrompt is! String || rawPrompt.trim().isEmpty) {
      throw const BadRequestException(
        'Please enter a message for the AI assistant.',
        code: 'empty_prompt',
      );
    }
    final prompt = rawPrompt.trim();
    if (prompt.length > maxPromptLength) {
      throw BadRequestException(
        'Prompt exceeds maximum length of $maxPromptLength characters.',
        code: 'prompt_too_long',
      );
    }

    String? conversationId;
    final rawConversationId = json['conversationId'];
    if (rawConversationId != null) {
      if (rawConversationId is! String) {
        throw const BadRequestException(
          'conversationId must be a string.',
          code: 'invalid_conversation_id',
        );
      }
      final trimmedConvId = rawConversationId.trim();
      if (trimmedConvId.isNotEmpty) {
        if (!_safeIdPattern.hasMatch(trimmedConvId)) {
          throw const BadRequestException(
            'conversationId contains invalid characters.',
            code: 'invalid_conversation_id',
          );
        }
        conversationId = trimmedConvId;
      }
    }

    String? idempotencyKey;
    final rawKey = json['idempotencyKey'];
    if (rawKey != null) {
      if (rawKey is! String) {
        throw const BadRequestException(
          'idempotencyKey must be a string.',
          code: 'invalid_idempotency_key',
        );
      }
      final trimmedKey = rawKey.trim();
      if (trimmedKey.length > 128) {
        throw const BadRequestException(
          'idempotencyKey must be at most 128 characters.',
          code: 'invalid_idempotency_key',
        );
      }
      if (trimmedKey.isNotEmpty) {
        idempotencyKey = trimmedKey;
      }
    }

    AssistantPlaybackContextDto? context;
    final rawContext = json['context'];
    if (rawContext is Map) {
      context = AssistantPlaybackContextDto.fromJson(
        Map<String, dynamic>.from(rawContext),
      );
    }

    return SendAssistantMessageDto(
      prompt: prompt,
      conversationId: conversationId,
      idempotencyKey: idempotencyKey,
      context: context,
    );
  }
}
