import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/utils/duration_utils.dart';
import '../services/audio_spectrum_processor.dart';
import '../services/audio_visualizer_service.dart';

/// Interactive Monstercat-inspired audio-reactive spectrum visualizer + tactile
/// progress slider with tabular timestamps matching Cadence AI's Now Playing UI.
///
/// Renders 32 real-time frequency bars (bass -> midrange -> treble) with
/// 60 FPS attack/decay interpolation, peak-hold caps, and real spectral-flux
/// beat accents inside an isolated [RepaintBoundary] without rebuilding the
/// parent screen. Automatically suspends native capture and ticks when hidden,
/// paused, silent, or unavailable.
class PlayerProgressBar extends StatefulWidget {
  const PlayerProgressBar({
    super.key,
    required this.position,
    required this.duration,
    this.bufferedPosition = Duration.zero,
    this.statusLabel,
    this.waveformSeed = '',
    this.visualizerBands,
    this.visualizerService,
    this.isPlaying = false,
    this.enclosed = false,
    this.onSeek,
    this.onRequestLiveSpectrum,
  });

  final Duration position;
  final Duration duration;
  final Duration bufferedPosition;
  final String? statusLabel;
  final String waveformSeed;
  final ValueListenable<List<double>>? visualizerBands;
  final AudioVisualizerService? visualizerService;
  final bool isPlaying;
  final bool enclosed;
  final ValueChanged<Duration>? onSeek;
  final VoidCallback? onRequestLiveSpectrum;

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

  static const int _barCount = 32;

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
    final playheadIndex = progress <= 0
        ? -1
        : ((progress * _barCount).ceil() - 1).clamp(0, _barCount - 1);

    final effectiveBands =
        widget.visualizerBands ?? widget.visualizerService?.bandsListenable;
    final service = widget.visualizerService;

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
                height: 46,
                width: double.infinity,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Positioned.fill(
                      child: _MonstercatSpectrumVisualizer(
                        key: const Key('now_playing_visualizer'),
                        barCount: _barCount,
                        maxHeight: 46,
                        playheadIndex: playheadIndex,
                        bufferedProgress: bufferedProgress,
                        isPlaying: widget.isPlaying,
                        visualizerBands: effectiveBands,
                        visualizerService: service,
                      ),
                    ),
                    if (service != null && widget.onRequestLiveSpectrum != null)
                      ValueListenableBuilder<VisualizerUnavailableReason>(
                        valueListenable: service.unavailableReasonListenable,
                        builder: (context, reason, _) {
                          if (!widget.isPlaying ||
                              reason !=
                                  VisualizerUnavailableReason
                                      .permissionDenied) {
                            return const SizedBox.shrink();
                          }
                          return Material(
                            color: _cardSurface.withValues(alpha: 0.90),
                            shape: StadiumBorder(
                              side: BorderSide(
                                color: _primaryViolet.withValues(alpha: 0.38),
                              ),
                            ),
                            child: InkWell(
                              key: const Key('enable_live_spectrum_button'),
                              borderRadius: BorderRadius.circular(999),
                              onTap: widget.onRequestLiveSpectrum,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 5,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.graphic_eq_rounded,
                                      size: 14,
                                      color: _primaryViolet,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'Enable Live Spectrum',
                                      style: TextStyle(
                                        color: _primaryFixed,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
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
}

class _MonstercatSpectrumVisualizer extends StatefulWidget {
  const _MonstercatSpectrumVisualizer({
    super.key,
    required this.barCount,
    required this.maxHeight,
    required this.playheadIndex,
    required this.bufferedProgress,
    required this.isPlaying,
    required this.visualizerBands,
    required this.visualizerService,
  });

  final int barCount;
  final double maxHeight;
  final int playheadIndex;
  final double bufferedProgress;
  final bool isPlaying;
  final ValueListenable<List<double>>? visualizerBands;
  final AudioVisualizerService? visualizerService;

  @override
  State<_MonstercatSpectrumVisualizer> createState() =>
      _MonstercatSpectrumVisualizerState();
}

class _MonstercatSpectrumVisualizerState
    extends State<_MonstercatSpectrumVisualizer>
    with SingleTickerProviderStateMixin {
  late final ValueNotifier<int> _paintTick;
  late final Ticker _ticker;
  late List<double> _displayedLevels;
  late List<double> _targetLevels;
  late List<double> _peakLevels;
  late List<int> _peakHoldFrames;
  double _beatIntensity = 0.0;
  bool _hasAcquiredConsumer = false;
  bool _tickerEnabled = true;

  static const double _attackAlpha = 0.56;
  static const double _decayAlpha = 0.16;
  static const int _peakHoldTicks = 12;
  static const double _peakFallPerFrame = 0.018;

  @override
  void initState() {
    super.initState();
    _paintTick = ValueNotifier<int>(0);
    _displayedLevels = List<double>.filled(widget.barCount, 0.0);
    _targetLevels = List<double>.filled(widget.barCount, 0.0);
    _peakLevels = List<double>.filled(widget.barCount, 0.0);
    _peakHoldFrames = List<int>.filled(widget.barCount, 0);
    _ticker = createTicker(_onTick);
    _attachListeners();
    _syncTargetFromSource();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.of(context);
    _tickerEnabled = enabled;
    _syncConsumerRegistration(enabled);
    if (!enabled && _ticker.isActive) {
      _ticker.stop();
    } else if (enabled && _needsAnimation) {
      _ensureTickerRunning();
    }
  }

  @override
  void didUpdateWidget(covariant _MonstercatSpectrumVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visualizerBands != widget.visualizerBands ||
        oldWidget.visualizerService != widget.visualizerService) {
      _detachListeners(oldWidget);
      if (_hasAcquiredConsumer) {
        oldWidget.visualizerService?.releaseConsumer();
        _hasAcquiredConsumer = false;
      }
      _attachListeners();
      _syncConsumerRegistration(_tickerEnabled);
    }
    if (oldWidget.isPlaying != widget.isPlaying) {
      _syncTargetFromSource();
    }
  }

  void _syncConsumerRegistration(bool visible) {
    final service = widget.visualizerService;
    if (service == null) return;
    if (visible && !_hasAcquiredConsumer) {
      service.acquireConsumer();
      _hasAcquiredConsumer = true;
    } else if (!visible && _hasAcquiredConsumer) {
      service.releaseConsumer();
      _hasAcquiredConsumer = false;
    }
  }

  void _attachListeners() {
    final service = widget.visualizerService;
    if (service != null) {
      service.spectrumFrameListenable.addListener(_onSourceUpdated);
    } else {
      widget.visualizerBands?.addListener(_onSourceUpdated);
    }
  }

  void _detachListeners([_MonstercatSpectrumVisualizer? target]) {
    final w = target ?? widget;
    final service = w.visualizerService;
    if (service != null) {
      service.spectrumFrameListenable.removeListener(_onSourceUpdated);
    } else {
      w.visualizerBands?.removeListener(_onSourceUpdated);
    }
  }

  void _onSourceUpdated() {
    if (!mounted) return;
    _syncTargetFromSource();
  }

  void _syncTargetFromSource() {
    final service = widget.visualizerService;
    if (!widget.isPlaying) {
      for (var i = 0; i < _targetLevels.length; i++) {
        _targetLevels[i] = 0.0;
      }
      _beatIntensity = 0.0;
    } else if (service != null) {
      final frame = service.spectrumFrameListenable.value;
      final resampled = AudioSpectrumProcessor.resampleAndNormalize(
        frame.bars,
        widget.barCount,
      );
      for (var i = 0; i < _targetLevels.length; i++) {
        _targetLevels[i] = resampled[i];
      }
      _beatIntensity = frame.beatIntensity;
    } else {
      final raw = widget.visualizerBands?.value ?? const <double>[];
      final resampled = AudioSpectrumProcessor.resampleAndNormalize(
        raw,
        widget.barCount,
      );
      for (var i = 0; i < _targetLevels.length; i++) {
        _targetLevels[i] = resampled[i];
      }
      _beatIntensity = 0.0;
    }

    if (_tickerEnabled && _needsAnimation) {
      _ensureTickerRunning();
    } else {
      _paintTick.value++;
    }
  }

  bool get _needsAnimation {
    for (var i = 0; i < _displayedLevels.length; i++) {
      if ((_targetLevels[i] - _displayedLevels[i]).abs() > 0.002) {
        return true;
      }
      if (_peakLevels[i] > 0.002 && _peakLevels[i] > _displayedLevels[i]) {
        return true;
      }
    }
    return false;
  }

  void _ensureTickerRunning() {
    if (!_ticker.isActive && mounted && _tickerEnabled) {
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    if (!mounted) return;
    var stillMoving = false;

    for (var i = 0; i < _displayedLevels.length; i++) {
      final target = _targetLevels[i];
      final current = _displayedLevels[i];
      final alpha = target >= current ? _attackAlpha : _decayAlpha;
      var next = current + (target - current) * alpha;
      if ((target - next).abs() < 0.002) {
        next = target;
      } else {
        stillMoving = true;
      }
      _displayedLevels[i] = next.clamp(0.0, 1.0);

      // Peak-hold cap update with gravity falloff.
      if (_displayedLevels[i] >= _peakLevels[i]) {
        _peakLevels[i] = _displayedLevels[i];
        _peakHoldFrames[i] = _peakHoldTicks;
      } else if (_peakHoldFrames[i] > 0) {
        _peakHoldFrames[i]--;
        stillMoving = true;
      } else if (_peakLevels[i] > _displayedLevels[i]) {
        _peakLevels[i] = math.max(
          _displayedLevels[i],
          _peakLevels[i] - _peakFallPerFrame,
        );
        if (_peakLevels[i] < 0.002) {
          _peakLevels[i] = 0.0;
        }
        if (_peakLevels[i] > _displayedLevels[i]) {
          stillMoving = true;
        }
      }
    }

    _paintTick.value++;

    if (!stillMoving && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _detachListeners();
    if (_hasAcquiredConsumer) {
      widget.visualizerService?.releaseConsumer();
      _hasAcquiredConsumer = false;
    }
    _ticker.dispose();
    _paintTick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _MonstercatSpectrumPainter(
          repaint: _paintTick,
          levels: _displayedLevels,
          peaks: _peakLevels,
          beatIntensity: _beatIntensity,
          playheadIndex: widget.playheadIndex,
          bufferedProgress: widget.bufferedProgress,
          isPlaying: widget.isPlaying,
        ),
      ),
    );
  }
}

class _MonstercatSpectrumPainter extends CustomPainter {
  _MonstercatSpectrumPainter({
    required super.repaint,
    required this.levels,
    required this.peaks,
    required this.beatIntensity,
    required this.playheadIndex,
    required this.bufferedProgress,
    required this.isPlaying,
  });

  final List<double> levels;
  final List<double> peaks;
  final double beatIntensity;
  final int playheadIndex;
  final double bufferedProgress;
  final bool isPlaying;

  static const Color _bassViolet = Color(0xFFA078FF);
  static const Color _midLavender = Color(0xFFD0BCFF);
  static const Color _trebleBlue = Color(0xFFADC6FF);
  static const Color _peakCapColor = Color(0xFFE9DDFF);
  static const Color _restingBar = Color(0xFF34343E);

  @override
  void paint(Canvas canvas, Size size) {
    final count = levels.length;
    if (count == 0 || size.width <= 0 || size.height <= 0) return;

    final slotWidth = size.width / count;
    final barWidth = (slotWidth - 2.6).clamp(2.2, 8.0);
    final radius = Radius.circular(barWidth / 2);
    final barPaint = Paint()..style = PaintingStyle.fill;
    final peakPaint = Paint()..style = PaintingStyle.fill;
    const minRestingHeight = 3.0;
    const capHeight = 2.5;
    final usableHeight = math.max(1.0, size.height - capHeight - 2.0);

    for (var i = 0; i < count; i++) {
      final level = levels[i].clamp(0.0, 1.0);
      final peak = i < peaks.length ? peaks[i].clamp(0.0, 1.0) : 0.0;
      final t = count > 1 ? i / (count - 1) : 0.0;
      final left = i * slotWidth + (slotWidth - barWidth) / 2;

      final barHeight = level > 0.002
          ? (minRestingHeight + usableHeight * level).clamp(
              minRestingHeight,
              size.height,
            )
          : minRestingHeight;
      final top = size.height - barHeight;

      if (level > 0.002) {
        final spectrumColor = t < 0.5
            ? Color.lerp(_bassViolet, _midLavender, t * 2)!
            : Color.lerp(_midLavender, _trebleBlue, (t - 0.5) * 2)!;
        // Subtle bass-region luminance boost strictly driven by real beat energy.
        final isBassRegion = t < 0.28;
        final alpha = (0.78 + level * 0.22 + (isBassRegion ? beatIntensity * 0.12 : 0.0))
            .clamp(0.70, 1.0);
        barPaint.color = spectrumColor.withValues(alpha: alpha);
      } else {
        final threshold = (i + 1) / count;
        final isPlayed = i <= playheadIndex && playheadIndex >= 0;
        final isBuffered = !isPlayed && threshold <= bufferedProgress;
        barPaint.color = isPlayed
            ? _midLavender.withValues(alpha: 0.42)
            : (isBuffered ? _midLavender.withValues(alpha: 0.22) : _restingBar);
      }

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, barWidth, barHeight),
          radius,
        ),
        barPaint,
      );

      // Draw subtle Monstercat peak-hold cap above active bars.
      if (peak > 0.05) {
        final peakY = (size.height - (minRestingHeight + usableHeight * peak) - capHeight - 1.5)
            .clamp(0.0, size.height - capHeight);
        peakPaint.color = _peakCapColor.withValues(
          alpha: (0.45 + peak * 0.45).clamp(0.0, 0.92),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left, peakY, barWidth, capHeight),
            const Radius.circular(1.25),
          ),
          peakPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MonstercatSpectrumPainter oldDelegate) {
    return oldDelegate.playheadIndex != playheadIndex ||
        oldDelegate.bufferedProgress != bufferedProgress ||
        oldDelegate.isPlaying != isPlaying ||
        oldDelegate.beatIntensity != beatIntensity ||
        oldDelegate.levels.length != levels.length;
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
