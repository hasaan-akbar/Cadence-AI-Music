import 'package:flutter/material.dart';

import '../widgets/audio_quality_selector.dart';

/// Screen for configuring audio streaming and playback quality.
class AudioSettingsScreen extends StatelessWidget {
  const AudioSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Audio Settings')),
      body: const AudioQualitySelector(selectedQuality: 'High'),
    );
  }
}
