import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/duration_utils.dart';
import '../models/lyrics_line_model.dart';
import '../models/lyrics_model.dart';

/// Renders an individual lyric line with real-time active, upcoming, and past
/// visual states (Phase 6 Stage 2), optional Roman/translation dual display,
/// low-confidence indicator (SRS FR-LYR-06), RTL/LTR directionality, and
/// tap-to-seek behavior.
class LyricsLineWidget extends StatelessWidget {
  const LyricsLineWidget({
    super.key,
    required this.line,
    this.isActive = false,
    this.isUpcoming = false,
    this.isPast = false,
    this.isSynchronized = true,
    this.showTranslation = false,
    this.outputMode = LyricsOutputMode.source,
    this.lineProgress = 0.0,
    this.fontScale = 1.0,
    this.textDirection = TextDirection.ltr,
    this.overrideRomanText,
    this.onTap,
  });

  final LyricsLineModel line;
  final bool isActive;
  final bool isUpcoming;
  final bool isPast;
  final bool isSynchronized;
  final bool showTranslation;
  final LyricsOutputMode outputMode;
  final double lineProgress;
  final double fontScale;
  final TextDirection textDirection;
  final String? overrideRomanText;
  final VoidCallback? onTap;

  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _secondaryFixed = Color(0xFFD8E2FF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static final RegExp _sectionHeaderRe = RegExp(r'^\[([^\[\]]{1,48})\]$');

  @override
  Widget build(BuildContext context) {
    final primaryText = _resolvePrimaryText();
    final secondaryText = _resolveSecondaryText();
    final isRtl = textDirection == TextDirection.rtl;

    // Render bracketed structural section markers (e.g., [Verse 1], [Chorus])
    // as clean Neo Note section headers without altering line indices.
    final sectionMatch = _sectionHeaderRe.firstMatch(primaryText.trim());
    if (sectionMatch != null && !line.hasTimestamp) {
      final sectionLabel = sectionMatch.group(1)!.trim();
      return RepaintBoundary(
        child: Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 4, left: 6, right: 6),
          child: Directionality(
            textDirection: textDirection,
            child: Row(
              mainAxisAlignment: isRtl
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.start,
              children: [
                Container(
                  width: 3,
                  height: 14,
                  decoration: BoxDecoration(
                    color: _primaryViolet.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    sectionLabel.toUpperCase(),
                    style: TextStyle(
                      color: _primaryViolet,
                      fontSize: (11.5 * fontScale).clamp(10.0, 16.0),
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final double opacity;
    final Color primaryColor;
    final double primaryFontSize;
    final FontWeight primaryFontWeight;

    if (!isSynchronized) {
      opacity = 0.92;
      primaryColor = _textSecondary;
      primaryFontSize = 19.5 * fontScale;
      primaryFontWeight = FontWeight.w600;
    } else if (isActive) {
      opacity = 1.0;
      primaryColor = _textPrimary;
      primaryFontSize = 23.5 * fontScale;
      primaryFontWeight = FontWeight.w700;
    } else if (isUpcoming) {
      opacity = 0.88;
      primaryColor = _secondaryFixed;
      primaryFontSize = 20.5 * fontScale;
      primaryFontWeight = FontWeight.w600;
    } else if (isPast) {
      opacity = 0.48;
      primaryColor = _textSecondary;
      primaryFontSize = 19.0 * fontScale;
      primaryFontWeight = FontWeight.w500;
    } else {
      opacity = 0.72;
      primaryColor = _textSecondary;
      primaryFontSize = 19.0 * fontScale;
      primaryFontWeight = FontWeight.w500;
    }

    final showActiveHighlight = isActive && isSynchronized;

    return RepaintBoundary(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            opacity: opacity,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: showActiveHighlight ? 12 : 6,
                vertical: showActiveHighlight ? 12 : 8,
              ),
              decoration: BoxDecoration(
                color: showActiveHighlight
                    ? _primaryViolet.withValues(alpha: 0.12)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: showActiveHighlight
                      ? _primaryViolet.withValues(alpha: 0.38)
                      : Colors.transparent,
                  width: 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: isRtl
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (showActiveHighlight) ...[
                    Row(
                      mainAxisAlignment: isRtl
                          ? MainAxisAlignment.end
                          : MainAxisAlignment.start,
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
                  Directionality(
                    textDirection: textDirection,
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      style: TextStyle(
                        fontFamily: AppFonts.display,
                        color: primaryColor,
                        fontSize: primaryFontSize,
                        fontWeight: primaryFontWeight,
                        height: isActive ? 1.35 : 1.45,
                      ),
                      child: Text(
                        primaryText,
                        softWrap: true,
                        textAlign: isRtl ? TextAlign.right : TextAlign.left,
                      ),
                    ),
                  ),
                  if (secondaryText != null) ...[
                    const SizedBox(height: 5),
                    Directionality(
                      textDirection: textDirection,
                      child: Text(
                        secondaryText,
                        softWrap: true,
                        textAlign: isRtl ? TextAlign.right : TextAlign.left,
                        style: TextStyle(
                          color: isActive ? _secondaryFixed : _secondaryBlue,
                          fontSize: (isActive ? 14.5 : 12.5) * fontScale,
                          fontStyle: isActive
                              ? FontStyle.italic
                              : FontStyle.normal,
                          fontWeight: isActive
                              ? FontWeight.w500
                              : FontWeight.w400,
                          height: 1.38,
                        ),
                      ),
                    ),
                  ],
                  if (showActiveHighlight) ...[
                    const SizedBox(height: 10),
                    _ActiveLineProgressSegments(progress: lineProgress),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _resolvePrimaryText() {
    switch (outputMode) {
      case LyricsOutputMode.roman:
        if (overrideRomanText != null && overrideRomanText!.trim().isNotEmpty) {
          return overrideRomanText!;
        }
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
