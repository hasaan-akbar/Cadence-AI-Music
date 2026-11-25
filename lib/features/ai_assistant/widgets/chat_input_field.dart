import 'package:flutter/material.dart';

/// Text input bar for sending prompts to the AI assistant.
class ChatInputField extends StatelessWidget {
  const ChatInputField({super.key, this.controller, this.onSend});

  final TextEditingController? controller;
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: controller,
            decoration: const InputDecoration(
              hintText: 'Ask Cadence AI about music...',
            ),
          ),
        ),
        IconButton(onPressed: onSend, icon: const Icon(Icons.send)),
      ],
    );
  }
}
