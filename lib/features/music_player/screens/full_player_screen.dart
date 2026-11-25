import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../widgets/playback_options.dart';
import '../widgets/player_background.dart';
import '../widgets/player_controls.dart';
import '../widgets/player_progress_bar.dart';
import '../widgets/player_track_info.dart';

/// Full-screen audio player view.
class FullPlayerScreen extends StatelessWidget {
  const FullPlayerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Now Playing')),
      body: const PlayerBackground(
        child: Padding(
          padding: EdgeInsets.all(AppDimensions.lg),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PlayerTrackInfo(
                title: 'Select a Track',
                artistName: 'Cadence AI',
              ),
              SizedBox(height: AppDimensions.md),
              PlayerProgressBar(
                position: Duration.zero,
                duration: Duration.zero,
              ),
              PlayerControls(),
              PlaybackOptions(),
            ],
          ),
        ),
      ),
    );
  }
}
