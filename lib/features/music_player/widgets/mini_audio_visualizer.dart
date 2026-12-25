import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Compact 4-bar audio-reactive visualizer shown at the trailing edge of the
/// active local song row.
///
/// Passes [bandsListenable] directly to [CustomPainter.repaint] inside an
/// isolated [RepaintBoundary] so incoming FFT frames repaint with zero widget
/// tree rebuilds or list allocations.
class MiniAudioVisualizer extends StatelessWidget {
  const MiniAudioVisualizer({
    super.key,
    required this.bandsListenable,
    required this.isPlaying,
    this.width = 22,
    this.height = 18,
  });

  final ValueListenable<List<double>> bandsListenable;
  final bool isPlaying;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        key: const Key('mini_audio_visualizer'),
        width: width,
        height: height,
        child: CustomPaint(
          painter: _MiniBarsPainter(
            bandsListenable: bandsListenable,
            isPlaying: isPlaying,
          ),
        ),
      ),
    );
  }
}

class _MiniBarsPainter extends CustomPainter {
  _MiniBarsPainter({
    required this.bandsListenable,
    required this.isPlaying,
  }) : super(repaint: bandsListenable);

  final ValueListenable<List<double>> bandsListenable;
  final bool isPlaying;

  static const int _bars = 4;
  static const List<Color> _colors = <Color>[
    Color(0xFFA078FF),
    Color(0xFFD0BCFF),
    Color(0xFFBEA8FF),
    Color(0xFFADC6FF),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    const gap = 2.0;
    final barWidth = ((size.width - gap * (_bars - 1)) / _bars).clamp(2.5, 4.5);
    final minH = (size.height * 0.20).clamp(3.0, 4.5);
    final paint = Paint()..style = PaintingStyle.fill;
    final bands = bandsListenable.value;

    for (var i = 0; i < _bars; i++) {
      final level = _sampleBand(bands, i);
      final h = isPlaying
          ? (minH + (size.height - minH) * level).clamp(minH, size.height)
          : minH;
      final left = i * (barWidth + gap);
      final top = size.height - h;
      paint.color = (isPlaying && level > 0.01)
          ? _colors[i]
          : _colors[i].withValues(alpha: 0.40);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, barWidth, h),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  double _sampleBand(List<double> bands, int barIndex) {
    if (bands.isEmpty) return 0.0;
    final idx = ((barIndex * bands.length) / _bars).floor().clamp(
      0,
      bands.length - 1,
    );
    final val = bands[idx];
    if (val.isNaN || val.isInfinite) return 0.0;
    return val.clamp(0.0, 1.0);
  }

  @override
  bool shouldRepaint(covariant _MiniBarsPainter oldDelegate) {
    return oldDelegate.isPlaying != isPlaying ||
        oldDelegate.bandsListenable != bandsListenable;
  }
}
