import 'package:flutter/material.dart';

import 'mood_selector.dart';
import 'playlist_duration_selector.dart';

/// Combined configuration panel for AI playlist generation parameters.
class PlaylistGenerationOptions extends StatelessWidget {
  const PlaylistGenerationOptions({
    super.key,
    this.selectedMood = 'Chill',
    this.durationMinutes = 30,
  });

  final String selectedMood;
  final int durationMinutes;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MoodSelector(selectedMood: selectedMood),
        const SizedBox(height: 16),
        PlaylistDurationSelector(minutes: durationMinutes),
      ],
    );
  }
}
