import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../models/chat_message_model.dart';

/// Chat bubble rendering user or assistant messages.
class ChatMessageBubble extends StatelessWidget {
  const ChatMessageBubble({super.key, required this.message});

  final ChatMessageModel message;

  @override
  Widget build(BuildContext context) {
    final alignment = message.isUser
        ? Alignment.centerRight
        : Alignment.centerLeft;
    return Align(
      alignment: alignment,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: AppDimensions.xs),
        padding: const EdgeInsets.all(AppDimensions.md),
        decoration: BoxDecoration(
          color: message.isUser
              ? Theme.of(context).colorScheme.primary
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        ),
        child: Text(message.content),
      ),
    );
  }
}
