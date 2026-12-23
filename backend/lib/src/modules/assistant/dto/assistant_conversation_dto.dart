import '../../../shared/exceptions/api_exception.dart';

/// Validated request DTO for `POST /api/v1/assistant/conversations`.
class CreateAssistantConversationDto {
  const CreateAssistantConversationDto({this.title});

  static const int maxTitleLength = 120;

  final String? title;

  factory CreateAssistantConversationDto.fromJson(Map<String, dynamic> json) {
    final rawTitle = json['title'];
    if (rawTitle == null) {
      return const CreateAssistantConversationDto();
    }
    if (rawTitle is! String) {
      throw const BadRequestException(
        'Conversation title must be a string.',
        code: 'invalid_conversation_title',
      );
    }
    final trimmed = rawTitle.trim();
    if (trimmed.length > maxTitleLength) {
      throw const BadRequestException(
        'Conversation title must be at most $maxTitleLength characters.',
        code: 'invalid_conversation_title',
      );
    }
    return CreateAssistantConversationDto(
      title: trimmed.isEmpty ? null : trimmed,
    );
  }
}

/// Validated request DTO for `PATCH /api/v1/assistant/conversations/<id>`.
class UpdateAssistantConversationDto {
  const UpdateAssistantConversationDto({this.title, this.isArchived});

  static const int maxTitleLength = 120;

  final String? title;
  final bool? isArchived;

  factory UpdateAssistantConversationDto.fromJson(Map<String, dynamic> json) {
    String? title;
    if (json.containsKey('title')) {
      final rawTitle = json['title'];
      if (rawTitle is! String || rawTitle.trim().isEmpty) {
        throw const BadRequestException(
          'Conversation title must be a non-empty string.',
          code: 'invalid_conversation_title',
        );
      }
      final trimmed = rawTitle.trim();
      if (trimmed.length > maxTitleLength) {
        throw const BadRequestException(
          'Conversation title must be at most $maxTitleLength characters.',
          code: 'invalid_conversation_title',
        );
      }
      title = trimmed;
    }

    bool? isArchived;
    if (json.containsKey('isArchived')) {
      final rawArchived = json['isArchived'];
      if (rawArchived is! bool) {
        throw const BadRequestException(
          'isArchived must be a boolean.',
          code: 'invalid_archive_flag',
        );
      }
      isArchived = rawArchived;
    }

    if (title == null && isArchived == null) {
      throw const BadRequestException(
        'Provide at least one updatable field ("title" or "isArchived").',
        code: 'empty_conversation_update',
      );
    }

    return UpdateAssistantConversationDto(title: title, isArchived: isArchived);
  }
}
