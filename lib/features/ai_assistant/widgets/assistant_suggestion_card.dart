import 'package:flutter/material.dart';

/// Card displaying a suggested conversational prompt.
class AssistantSuggestionCard extends StatelessWidget {
  const AssistantSuggestionCard({super.key, required this.prompt, this.onTap});

  final String prompt;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        onTap: onTap,
        leading: const Icon(Icons.auto_awesome),
        title: Text(prompt),
      ),
    );
  }
}
