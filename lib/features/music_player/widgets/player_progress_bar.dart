import 'package:flutter/material.dart';

import '../../../core/utils/duration_utils.dart';

/// Interactive acoustic waveform scrubber + tactile progress slider with
/// tabular timestamps matching Stitch `cadence_ai_now_playing_player` and
/// `cadence_ai_full_player`.
class PlayerProgressBar extends StatefulWidget {
  const PlayerProgressBar({
    super.key,
    required this.position,
    required this.duration,
    this.bufferedPosition = Duration.zero,
    this.statusLabel,
    this.waveformSeed = '',
    this.enclosed = false,
    this.onSeek,
  });

  final Duration position;
  final Duration duration;
  final Duration bufferedPosition;
  final String? statusLabel;
  final String waveformSeed;
  final bool enclosed;
  final ValueChanged<Duration>? onSeek;

  @override
  State<PlayerProgressBar> createState() => _PlayerProgressBarState();
}

class _PlayerProgressBarState extends State<PlayerProgressBar> {
  static const Color _cardSurface = Color(0xFF1B1B24);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryFixed = Color(0xFFE9DDFF);
  static const Color _inactiveBar = Color(0xFF34343E);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  static const int _barCount = 28;

  double? _draggingMs;

  void _seekFromWaveformOffset(double dx, double width, int totalMs) {
    if (widget.onSeek == null || totalMs <= 0 || width <= 0) return;
    final ratio = (dx / width).clamp(0.0, 1.0);
    final targetMs = (ratio * totalMs).round();
    setState(() => _draggingMs = null);
    widget.onSeek!(Duration(milliseconds: targetMs));
  }

  void _previewWaveformDrag(double dx, double width, int totalMs) {
    if (widget.onSeek == null || totalMs <= 0 || width <= 0) return;
    final ratio = (dx / width).clamp(0.0, 1.0);
    setState(() => _draggingMs = ratio * totalMs);
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = widget.duration.inMilliseconds;
    final maxMs = totalMs > 0 ? totalMs.toDouble() : 1.0;
    final effectiveMs =
        (_draggingMs ?? widget.position.inMilliseconds.toDouble()).clamp(
          0.0,
          totalMs > 0 ? totalMs.toDouble() : 0.0,
        );
    final effectivePosition = Duration(milliseconds: effectiveMs.round());
    final remaining = widget.duration - effectivePosition;
    final clampedRemaining = remaining.isNegative ? Duration.zero : remaining;
    final progress = totalMs > 0
        ? (effectiveMs / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final bufferedProgress = totalMs > 0
        ? (widget.bufferedPosition.inMilliseconds / totalMs).clamp(0.0, 1.0)
        : 0.0;
    final heights = _waveformHeights(widget.waveformSeed);
    final playheadIndex = progress <= 0
        ? -1
        : ((progress * _barCount).ceil() - 1).clamp(0, _barCount - 1);

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return GestureDetector(
              key: const Key('full_player_waveform_scrubber'),
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) => _seekFromWaveformOffset(
                details.localPosition.dx,
                width,
                totalMs,
              ),
              onHorizontalDragUpdate: (details) => _previewWaveformDrag(
                details.localPosition.dx,
                width,
                totalMs,
              ),
              onHorizontalDragEnd: (_) {
                if (_draggingMs != null && widget.onSeek != null) {
                  final target = Duration(milliseconds: _draggingMs!.round());
                  setState(() => _draggingMs = null);
                  widget.onSeek!(target);
                }
              },
              child: SizedBox(
                height: 36,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: List<Widget>.generate(_barCount, (index) {
                    final threshold = (index + 1) / _barCount;
                    final isPlayhead = index == playheadIndex;
                    final filled = index < playheadIndex || isPlayhead;
                    final buffered = !filled && threshold <= bufferedProgress;

                    Color barColor;
                    if (isPlayhead) {
                      barColor = _primaryFixed;
                    } else if (filled) {
                      final ramp = index < 4 ? 0.55 + (index * 0.1) : 1.0;
                      barColor = _primaryViolet.withValues(alpha: ramp);
                    } else if (buffered) {
                      barColor = _primaryViolet.withValues(alpha: 0.30);
                    } else {
                      barColor = _inactiveBar;
                    }

                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1.5),
                        child: Container(
                          height: heights[index],
                          decoration: BoxDecoration(
                            color: barColor,
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: isPlayhead
                                ? <BoxShadow>[
                                    BoxShadow(
                                      color: _primaryFixed.withValues(
                                        alpha: 0.65,
                                      ),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 2),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: _primaryViolet,
            inactiveTrackColor: _inactiveBar,
            thumbColor: _primaryFixed,
            overlayColor: _primaryViolet.withValues(alpha: 0.18),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            trackShape: const _FullWidthSliderTrackShape(),
          ),
          child: Slider(
            key: const Key('full_player_seek_slider'),
            value: effectiveMs.clamp(0.0, maxMs),
            min: 0.0,
            max: maxMs,
            onChangeStart: (widget.onSeek != null && totalMs > 0)
                ? (value) => setState(() => _draggingMs = value)
                : null,
            onChanged: (widget.onSeek != null && totalMs > 0)
                ? (value) => setState(() => _draggingMs = value)
                : null,
            onChangeEnd: (widget.onSeek != null && totalMs > 0)
                ? (value) {
                    setState(() => _draggingMs = null);
                    widget.onSeek!(Duration(milliseconds: value.round()));
                  }
                : null,
          ),
        ),
        Row(
          children: [
            Text(
              DurationUtils.formatTrackDuration(effectivePosition),
              style: const TextStyle(
                color: _textPrimary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
            Expanded(
              child: Text(
                widget.statusLabel ?? '',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _primaryViolet,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '-${DurationUtils.formatTrackDuration(clampedRemaining)}',
              style: const TextStyle(
                color: _textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );

    if (!widget.enclosed) {
      return content;
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: _cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF28283F)),
      ),
      child: content,
    );
  }

  List<double> _waveformHeights(String seed) {
    const basePattern = <double>[
      8,
      12,
      20,
      16,
      24,
      34,
      28,
      20,
      24,
      34,
      28,
      24,
      34,
      20,
      30,
      24,
      16,
      28,
      20,
      12,
      24,
      16,
      10,
      20,
      12,
      8,
      6,
      10,
    ];
    final offset = seed.codeUnits.fold<int>(0, (acc, c) => acc + c) % _barCount;
    return List<double>.generate(
      _barCount,
      (i) => basePattern[(i + offset) % _barCount],
      growable: false,
    );
  }
}

class _FullWidthSliderTrackShape extends RoundedRectSliderTrackShape {
  const _FullWidthSliderTrackShape();

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final trackHeight = sliderTheme.trackHeight ?? 4;
    final trackTop = offset.dy + (parentBox.size.height - trackHeight) / 2;
    return Rect.fromLTWH(
      offset.dx,
      trackTop,
      parentBox.size.width,
      trackHeight,
    );
  }
}
