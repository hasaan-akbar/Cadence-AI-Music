import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';

/// Animated typing indicator shown strictly while an AI Assistant request is
/// actively in flight (SRS NFR-PERF-04, §18.5).
class TypingIndicator extends StatefulWidget {
  const TypingIndicator({
    super.key,
    this.statusLabel = 'Composing response...',
  });

  final String statusLabel;

  @override
  State<TypingIndicator> createState() => _TypingIndicatorState();
}

class _TypingIndicatorState extends State<TypingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _onPrimaryContainer = Color(0xFF340080);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: 'Cadence AI is responding',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              color: _primaryContainer,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.auto_awesome,
              size: 14,
              color: _onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _borderColor),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List<Widget>.generate(3, (index) {
                        final phase = (_controller.value - index * 0.2) % 1.0;
                        final opacity = phase < 0.5
                            ? 0.35 + (phase * 1.3)
                            : 1.0 - ((phase - 0.5) * 1.3);
                        return Container(
                          width: 6,
                          height: 6,
                          margin: EdgeInsets.only(right: index < 2 ? 4 : 0),
                          decoration: BoxDecoration(
                            color: _primaryViolet.withValues(
                              alpha: opacity.clamp(0.25, 1.0),
                            ),
                            shape: BoxShape.circle,
                          ),
                        );
                      }),
                    );
                  },
                ),
                const SizedBox(width: 10),
                Text(
                  widget.statusLabel,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
