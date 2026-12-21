import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../core/utils/duration_utils.dart';

/// Interactive acoustic frequency-bar visualizer + tactile progress slider with
/// tabular timestamps matching Cadence AI's Now Playing design.
///
/// When [visualizerBands] is supplied, the 28 frequency bars smoothly
/// interpolate toward live audio FFT (or playback-synchronized fallback)
/// bands inside an isolated [RepaintBoundary] without rebuilding the parent
/// screen.
class PlayerProgressBar extends StatefulWidget {
  const PlayerProgressBar({
    super.key,
    required this.position,
    required this.duration,
    this.bufferedPosition = Duration.zero,
    this.statusLabel,
    this.waveformSeed = '',
    this.visualizerBands,
    this.isPlaying = false,
    this.enclosed = false,
    this.onSeek,
  });

  final Duration position;
  final Duration duration;
  final Duration bufferedPosition;
  final String? statusLabel;
  final String waveformSeed;
  final ValueListenable<List<double>>? visualizerBands;
  final bool isPlaying;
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
                height: 40,
                width: double.infinity,
                child: _AnimatedWaveformVisualizer(
                  key: const Key('now_playing_visualizer'),
                  baseHeights: heights,
                  maxHeight: 40,
                  playheadIndex: playheadIndex,
                  bufferedProgress: bufferedProgress,
                  isPlaying: widget.isPlaying,
                  visualizerBands: widget.visualizerBands,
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

class _AnimatedWaveformVisualizer extends StatefulWidget {
  const _AnimatedWaveformVisualizer({
    super.key,
    required this.baseHeights,
    required this.maxHeight,
    required this.playheadIndex,
    required this.bufferedProgress,
    required this.isPlaying,
    required this.visualizerBands,
  });

  final List<double> baseHeights;
  final double maxHeight;
  final int playheadIndex;
  final double bufferedProgress;
  final bool isPlaying;
  final ValueListenable<List<double>>? visualizerBands;

  @override
  State<_AnimatedWaveformVisualizer> createState() =>
      _AnimatedWaveformVisualizerState();
}

class _AnimatedWaveformVisualizerState
    extends State<_AnimatedWaveformVisualizer> {
  late final ValueNotifier<int> _paintTick;
  late List<double> _displayedHeights;

  static const double _minBarHeight = 5.0;
  static const double _attackAlpha = 0.58;
  static const double _decayAlpha = 0.28;

  @override
  void initState() {
    super.initState();
    _paintTick = ValueNotifier<int>(0);
    _displayedHeights = List<double>.from(widget.baseHeights, growable: false);
    widget.visualizerBands?.addListener(_onBandsUpdated);
    _stepTowardTargets(immediate: !widget.isPlaying);
  }

  @override
  void didUpdateWidget(covariant _AnimatedWaveformVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visualizerBands != widget.visualizerBands) {
      oldWidget.visualizerBands?.removeListener(_onBandsUpdated);
      widget.visualizerBands?.addListener(_onBandsUpdated);
    }
    if (oldWidget.baseHeights.length != widget.baseHeights.length) {
      _displayedHeights = List<double>.from(
        widget.baseHeights,
        growable: false,
      );
    }
    _stepTowardTargets(immediate: !widget.isPlaying);
  }

  void _onBandsUpdated() {
    if (!mounted) return;
    _stepTowardTargets(immediate: false);
    _paintTick.value++;
  }

  void _stepTowardTargets({required bool immediate}) {
    final count = widget.baseHeights.length;
    final bands = widget.visualizerBands?.value;
    final hasLiveBands =
        widget.isPlaying && bands != null && bands.isNotEmpty;

    for (var i = 0; i < count; i++) {
      final base = widget.baseHeights[i].clamp(_minBarHeight, widget.maxHeight);
      final double target;
      if (!hasLiveBands) {
        target = base;
      } else {
        // Smoothly map the 16 FFT bands across all 28 bars (bass -> mids -> treble).
        final bandPos = bands.length > 1
            ? (i / math.max(1, count - 1)) * (bands.length - 1)
            : 0.0;
        final lo = bandPos.floor().clamp(0, bands.length - 1);
        final hi = bandPos.ceil().clamp(0, bands.length - 1);
        final frac = bandPos - lo;
        final level = (bands[lo] * (1.0 - frac) + bands[hi] * frac).clamp(
          0.0,
          1.0,
        );

        // Blend live FFT amplitude with subtle base contour so quiet passages
        // stay graceful and energetic beats peak cleanly without clipping.
        final fftHeight =
            _minBarHeight + (widget.maxHeight - _minBarHeight) * level;
        target = ((fftHeight * 0.78) + (base * 0.22)).clamp(
          _minBarHeight,
          widget.maxHeight,
        );
      }

      if (immediate) {
        _displayedHeights[i] = target;
      } else {
        final current = _displayedHeights[i];
        final alpha = target >= current ? _attackAlpha : _decayAlpha;
        _displayedHeights[i] = (current + (target - current) * alpha).clamp(
          _minBarHeight,
          widget.maxHeight,
        );
      }
    }
  }

  @override
  void dispose() {
    widget.visualizerBands?.removeListener(_onBandsUpdated);
    _paintTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _WaveformVisualizerPainter(
          repaint: _paintTick,
          heights: _displayedHeights,
          playheadIndex: widget.playheadIndex,
          bufferedProgress: widget.bufferedProgress,
          isPlaying: widget.isPlaying,
        ),
      ),
    );
  }
}

class _WaveformVisualizerPainter extends CustomPainter {
  _WaveformVisualizerPainter({
    required super.repaint,
    required this.heights,
    required this.playheadIndex,
    required this.bufferedProgress,
    required this.isPlaying,
  });

  final List<double> heights;
  final int playheadIndex;
  final double bufferedProgress;
  final bool isPlaying;

  static const Color _bassViolet = Color(0xFFA078FF);
  static const Color _midLavender = Color(0xFFD0BCFF);
  static const Color _trebleBlue = Color(0xFFADC6FF);
  static const Color _playheadColor = Color(0xFFE9DDFF);
  static const Color _inactiveBar = Color(0xFF34343E);

  @override
  void paint(Canvas canvas, Size size) {
    final count = heights.length;
    if (count == 0 || size.width <= 0 || size.height <= 0) return;

    final slotWidth = size.width / count;
    final barWidth = (slotWidth - 3.0).clamp(2.5, 9.0);
    final radius = Radius.circular(barWidth / 2);
    final paint = Paint()..style = PaintingStyle.fill;

    for (var i = 0; i < count; i++) {
      final threshold = (i + 1) / count;
      final isPlayhead = i == playheadIndex;
      final filled = i < playheadIndex || isPlayhead;
      final buffered = !filled && threshold <= bufferedProgress;

      final barHeight = heights[i].clamp(4.0, size.height);
      final left = i * slotWidth + (slotWidth - barWidth) / 2;
      final top = size.height - barHeight;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(left, top, barWidth, barHeight),
        radius,
      );

      if (isPlayhead) {
        paint.color = _playheadColor;
      } else if (filled) {
        final t = count > 1 ? i / (count - 1) : 0.0;
        final spectrumColor = t < 0.5
            ? Color.lerp(_bassViolet, _midLavender, t * 2)!
            : Color.lerp(_midLavender, _trebleBlue, (t - 0.5) * 2)!;
        final ramp = i < 3 ? 0.72 + (i * 0.09) : 1.0;
        paint.color = spectrumColor.withValues(alpha: ramp);
      } else if (buffered) {
        paint.color = _midLavender.withValues(alpha: 0.30);
      } else {
        paint.color = _inactiveBar;
      }

      canvas.drawRRect(rect, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformVisualizerPainter oldDelegate) {
    return oldDelegate.playheadIndex != playheadIndex ||
        oldDelegate.bufferedProgress != bufferedProgress ||
        oldDelegate.isPlaying != isPlaying ||
        oldDelegate.heights.length != heights.length;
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
