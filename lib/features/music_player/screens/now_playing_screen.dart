import 'package:flutter/material.dart';

import 'full_player_screen.dart';

/// Cadence AI Now Playing presentation (SRS Screen 27 Full Player Context,
/// consolidated with Screen 18 Full Player).
///
/// Reuses [FullPlayerScreen] and the single app-level [PlayerProvider] audio
/// session so every playback control operates on the same active track without
/// creating a second audio engine.
class NowPlayingScreen extends StatelessWidget {
  const NowPlayingScreen({super.key});

  /// Presents the Now Playing player with a smooth upward sheet-style slide
  /// transition over the current route while preserving active playback.
  static Future<void> showAsModal(BuildContext context) {
    return Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => const NowPlayingScreen(),
        transitionDuration: const Duration(milliseconds: 240),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        transitionsBuilder: (_, animation, _, child) {
          final offset = Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeOutCubic));
          return SlideTransition(
            position: animation.drive(offset),
            child: child,
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const FullPlayerScreen(
      presentationMode: PlayerPresentationMode.nowPlaying,
    );
  }
}
