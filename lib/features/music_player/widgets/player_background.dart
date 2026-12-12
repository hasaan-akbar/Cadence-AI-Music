import 'package:flutter/material.dart';

/// Ambient dark nocturnal canvas with subtle atmospheric violet and indigo
/// radial glows matching Stitch `cadence_ai_now_playing_player` and `DESIGN.md`.
class PlayerBackground extends StatelessWidget {
  const PlayerBackground({super.key, required this.child});

  final Widget child;

  static const Color _surfaceCanvas = Color(0xFF13121C);
  static const Color _primaryGlow = Color(0xFFA078FF);
  static const Color _secondaryGlow = Color(0xFF0566D9);

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: _surfaceCanvas,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  top: -70,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      width: 340,
                      height: 340,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: <Color>[
                            _primaryGlow.withValues(alpha: 0.22),
                            _primaryGlow.withValues(alpha: 0.06),
                            Colors.transparent,
                          ],
                          stops: const <double>[0.0, 0.55, 1.0],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 180,
                  right: -90,
                  child: Container(
                    width: 280,
                    height: 280,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: <Color>[
                          _secondaryGlow.withValues(alpha: 0.16),
                          _secondaryGlow.withValues(alpha: 0.04),
                          Colors.transparent,
                        ],
                        stops: const <double>[0.0, 0.55, 1.0],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}
