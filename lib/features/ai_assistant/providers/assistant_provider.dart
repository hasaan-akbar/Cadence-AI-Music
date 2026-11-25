import 'package:flutter/foundation.dart';

import '../models/chat_message_model.dart';
import '../repositories/assistant_repository.dart';

/// Manages chat history and typing status for the AI Assistant feature.
class AssistantProvider extends ChangeNotifier {
  AssistantProvider({AssistantRepository? repository})
    : _repository = repository ?? AssistantRepository();

  final AssistantRepository _repository;

  final List<ChatMessageModel> _messages = <ChatMessageModel>[];
  bool _isTyping = false;

  List<ChatMessageModel> get messages => List.unmodifiable(_messages);
  bool get isTyping => _isTyping;

  Future<void> sendPrompt(String text) async {
    if (text.trim().isEmpty) return;
    _messages.add(
      ChatMessageModel(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        content: text,
        isUser: true,
        timestamp: DateTime.now(),
      ),
    );
    _isTyping = true;
    notifyListeners();

    try {
      final response = await _repository.askAssistant(text);
      _messages.add(
        ChatMessageModel(
          id: DateTime.now().microsecondsSinceEpoch.toString(),
          content: response.replyText,
          isUser: false,
          timestamp: DateTime.now(),
        ),
      );
    } finally {
      _isTyping = false;
      notifyListeners();
    }
  }
}
