import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_text_field.dart';

/// Screen for text-to-music acoustic prompt generation.
class AcousticPromptScreen extends StatelessWidget {
  const AcousticPromptScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Acoustic Prompt')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: AppTextField(labelText: 'Describe the sound or instrumentation'),
      ),
    );
  }
}
