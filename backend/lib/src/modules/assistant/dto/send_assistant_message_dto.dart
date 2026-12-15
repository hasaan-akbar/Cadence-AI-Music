import '../../../shared/exceptions/api_exception.dart';

/// Optional playback context passed alongside a user's assistant prompt so the
/// AI assistant can ground answers in the currently playing track without
/// trusting client-side claims about ownership or permissions.
class AssistantPlaybackContextDto {
  const AssistantPlaybackContextDto({
    this.activeTrackId,
    this.activeTrackTitle,
    this.activeArtistName,
    this.activeLanguage,
  });

  final String? activeTrackId;
  final String? activeTrackTitle;
  final String? activeArtistName;
  final String? activeLanguage;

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
      activeLanguage: _cleanOptional(json['activeLanguage'], maxLength: 32),
    );
  }

  Map<String, Object?> toJson() {
    return <String, Object?>{
      if (activeTrackId != null) 'activeTrackId': activeTrackId,
      if (activeTrackTitle != null) 'activeTrackTitle': activeTrackTitle,
      if (activeArtistName != null) 'activeArtistName': activeArtistName,
      if (activeLanguage != null) 'activeLanguage': activeLanguage,
    };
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
    this.idempotencyKey,
    this.context,
  });

  final String prompt;
  final String? idempotencyKey;
  final AssistantPlaybackContextDto? context;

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
      idempotencyKey: idempotencyKey,
      context: context,
    );
  }
}
