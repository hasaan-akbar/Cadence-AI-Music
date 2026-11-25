import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/chat_input_field.dart';

/// Conversational screen for interacting with the Cadence AI music assistant.
class AiAssistantScreen extends StatelessWidget {
  const AiAssistantScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Cadence AI Assistant')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: Text('Ask for song recommendations, moods, or lyrics.'),
              ),
            ),
            ChatInputField(),
          ],
        ),
      ),
    );
  }
}
