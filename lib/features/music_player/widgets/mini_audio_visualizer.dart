import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Compact 4-bar animated visualizer shown at the trailing edge of the active
/// local song row without rebuilding sibling library list items.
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
        child: ValueListenableBuilder<List<double>>(
          valueListenable: bandsListenable,
          builder: (context, bands, _) {
            return CustomPaint(
              painter: _MiniBarsPainter(bands: bands, isPlaying: isPlaying),
            );
          },
        ),
      ),
    );
  }
}

class _MiniBarsPainter extends CustomPainter {
  _MiniBarsPainter({required this.bands, required this.isPlaying});

  final List<double> bands;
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
    final minH = (size.height * 0.22).clamp(3.0, 5.0);
    final paint = Paint()..style = PaintingStyle.fill;

    for (var i = 0; i < _bars; i++) {
      final level = _sampleBand(i);
      final h = isPlaying
          ? (minH + (size.height - minH) * level).clamp(minH, size.height)
          : minH;
      final left = i * (barWidth + gap);
      final top = size.height - h;
      paint.color = isPlaying
          ? _colors[i]
          : _colors[i].withValues(alpha: 0.45);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, barWidth, h),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  double _sampleBand(int barIndex) {
    if (bands.isEmpty) return 0.25;
    final idx = ((barIndex * bands.length) / _bars).floor().clamp(
      0,
      bands.length - 1,
    );
    return bands[idx].clamp(0.0, 1.0);
  }

  @override
  bool shouldRepaint(covariant _MiniBarsPainter oldDelegate) {
    return oldDelegate.isPlaying != isPlaying ||
        !listEquals(oldDelegate.bands, bands);
  }
}
