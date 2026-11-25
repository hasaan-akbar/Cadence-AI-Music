import 'package:flutter/material.dart';

import 'bpm_selector.dart';

/// Control panel for configuring AI synthesis parameters.
class SynthesisParameterPanel extends StatelessWidget {
  const SynthesisParameterPanel({super.key, this.bpm = 120});

  final int bpm;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: BpmSelector(bpm: bpm),
      ),
    );
  }
}
