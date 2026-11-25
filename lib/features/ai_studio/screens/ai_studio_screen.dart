import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/synthesis_parameter_panel.dart';

/// Hub screen for Cadence AI Studio tools.
class AiStudioScreen extends StatelessWidget {
  const AiStudioScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AI Studio')),
      body: const Padding(
        padding: EdgeInsets.all(AppDimensions.md),
        child: SynthesisParameterPanel(),
      ),
    );
  }
}
