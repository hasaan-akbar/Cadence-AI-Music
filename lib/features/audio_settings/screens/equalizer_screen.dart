import 'package:flutter/material.dart';

import '../widgets/equalizer_slider.dart';

/// Multi-band audio equalizer screen.
class EqualizerScreen extends StatelessWidget {
  const EqualizerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Equalizer')),
      body: const Center(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            EqualizerSlider(frequencyLabel: '60Hz', gainDb: 0),
            EqualizerSlider(frequencyLabel: '230Hz', gainDb: 0),
            EqualizerSlider(frequencyLabel: '910Hz', gainDb: 0),
            EqualizerSlider(frequencyLabel: '3.6kHz', gainDb: 0),
            EqualizerSlider(frequencyLabel: '14kHz', gainDb: 0),
          ],
        ),
      ),
    );
  }
}
