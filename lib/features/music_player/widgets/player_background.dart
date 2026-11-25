import 'package:flutter/material.dart';

import '../../../core/theme/app_gradients.dart';

/// Ambient gradient background container for the full-screen player.
class PlayerBackground extends StatelessWidget {
  const PlayerBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: AppGradients.playerBackgroundGradient,
      ),
      child: child,
    );
  }
}
