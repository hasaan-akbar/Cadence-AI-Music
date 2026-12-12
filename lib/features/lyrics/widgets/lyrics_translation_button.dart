import 'package:flutter/material.dart';

/// Pill toggle button for enabling or disabling dual-line lyric translations
/// matching Stitch `cadence_ai_synchronized_lyrics`.
class LyricsTranslationButton extends StatelessWidget {
  const LyricsTranslationButton({
    super.key,
    this.isEnabled = false,
    this.isAvailable = true,
    this.label = 'Translate',
    this.onPressed,
  });

  final bool isEnabled;
  final bool isAvailable;
  final String label;
  final VoidCallback? onPressed;

  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    final bgColor = isEnabled
        ? _primaryViolet.withValues(alpha: 0.20)
        : _surfaceHigh;
    final fgColor = !isAvailable
        ? _textSecondary.withValues(alpha: 0.45)
        : (isEnabled ? _primaryViolet : _textPrimary);

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: isAvailable ? onPressed : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 16,
                color: isAvailable ? _primaryViolet : fgColor,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: fgColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (isAvailable) ...[
                const SizedBox(width: 6),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: isEnabled
                        ? _tertiaryGreen
                        : _textSecondary.withValues(alpha: 0.4),
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
