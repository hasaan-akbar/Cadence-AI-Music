import 'package:flutter/material.dart';

/// Visual indicator shown while the AI assistant generates a response.
class TypingIndicator extends StatelessWidget {
  const TypingIndicator({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(8.0),
      child: Text('Cadence AI is thinking...'),
    );
  }
}
