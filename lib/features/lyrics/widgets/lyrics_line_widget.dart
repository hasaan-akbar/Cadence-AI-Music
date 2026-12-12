import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../models/lyrics_line_model.dart';
import '../models/lyrics_model.dart';

/// Renders an individual lyric line with active-state highlight, optional
/// Roman/translation dual display, low-confidence indicator (SRS FR-LYR-06),
/// and tap-to-seek behavior matching Stitch `cadence_ai_synchronized_lyrics`.
class LyricsLineWidget extends StatelessWidget {
  const LyricsLineWidget({
    super.key,
    required this.line,
    this.isActive = false,
    this.isPast = false,
    this.isSynchronized = true,
    this.showTranslation = false,
    this.outputMode = LyricsOutputMode.source,
    this.lineProgress = 0.0,
    this.fontScale = 1.0,
    this.onTap,
  });

  final LyricsLineModel line;
  final bool isActive;
  final bool isPast;
  final bool isSynchronized;
  final bool showTranslation;
  final LyricsOutputMode outputMode;
  final double lineProgress;
  final double fontScale;
  final VoidCallback? onTap;

  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryFixed = Color(0xFFD8E2FF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  @override
  Widget build(BuildContext context) {
    final primaryText = _resolvePrimaryText();
    final secondaryText = _resolveSecondaryText();
    final opacity = !isSynchronized
        ? 0.92
        : (isActive ? 1.0 : (isPast ? 0.42 : 0.78));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 220),
          opacity: opacity,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 4,
              vertical: isActive ? 12 : 8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isActive && isSynchronized) ...[
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: _primaryViolet.withValues(alpha: 0.20),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'NOW SINGING • ${DurationUtils.formatTrackDuration(line.startDuration)}',
                          style: const TextStyle(
                            color: _primaryViolet,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            fontFeatures: <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ),
                      if (line.isLowConfidence) ...[
                        const SizedBox(width: 8),
                        const Text(
                          'Uncertain lyric',
                          style: TextStyle(
                            color: Color(0xFFF59E0B),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  primaryText,
                  style: TextStyle(
                    fontFamily: AppFonts.display,
                    color: isActive ? _textPrimary : _textSecondary,
                    fontSize: (isActive ? 24 : 19.5) * fontScale,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                    height: isActive ? 1.32 : 1.44,
                    shadows: isActive
                        ? <Shadow>[
                            Shadow(
                              color: _primaryViolet.withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                ),
                if (secondaryText != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    secondaryText,
                    style: TextStyle(
                      color: isActive ? _secondaryFixed : _secondaryBlue,
                      fontSize: (isActive ? 14.5 : 12.5) * fontScale,
                      fontStyle: isActive ? FontStyle.italic : FontStyle.normal,
                      fontWeight: isActive ? FontWeight.w500 : FontWeight.w400,
                      height: 1.38,
                    ),
                  ),
                ],
                if (isActive && isSynchronized) ...[
                  const SizedBox(height: 10),
                  _ActiveLineProgressSegments(progress: lineProgress),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _resolvePrimaryText() {
    switch (outputMode) {
      case LyricsOutputMode.roman:
        return line.hasRoman ? line.romanText! : line.text;
      case LyricsOutputMode.translation:
        return line.hasTranslation ? line.translation! : line.text;
      case LyricsOutputMode.source:
        return line.text;
    }
  }

  String? _resolveSecondaryText() {
    if (outputMode == LyricsOutputMode.roman && line.hasRoman) {
      if (showTranslation && line.hasTranslation) {
        return line.translation;
      }
      return null;
    }
    if (outputMode == LyricsOutputMode.source &&
        showTranslation &&
        line.hasTranslation) {
      return line.translation;
    }
    if (outputMode == LyricsOutputMode.translation && line.hasTranslation) {
      return line.text;
    }
    return null;
  }
}

class _ActiveLineProgressSegments extends StatelessWidget {
  const _ActiveLineProgressSegments({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    const widths = <double>[32, 44, 26, 38, 18];
    final clamped = progress.clamp(0.0, 1.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List<Widget>.generate(widths.length, (index) {
        final threshold = (index + 1) / widths.length;
        final active = clamped >= threshold - 0.12;
        return Padding(
          padding: const EdgeInsets.only(right: 6),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: widths[index],
            height: 5,
            decoration: BoxDecoration(
              color: active
                  ? const Color(0xFFD0BCFF)
                  : const Color(0xFFD0BCFF).withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        );
      }),
    );
  }
}
