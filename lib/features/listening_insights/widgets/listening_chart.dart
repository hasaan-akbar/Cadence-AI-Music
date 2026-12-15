import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/app_text_styles.dart';
import '../models/listening_insights_model.dart';

/// Interactive 24-hour circadian listening curve and daily bar distribution
/// widget matching Stitch `cadence_ai_listening_insights` and backed strictly by
/// real aggregated listening history.
class ListeningChart extends StatelessWidget {
  const ListeningChart({
    super.key,
    this.values = const <double>[],
    this.hourlyActivity = const <HourlyActivityPoint>[],
    this.dailyActivity = const <DailyActivityPoint>[],
    this.selectedHour = 14,
    this.onHourChanged,
  });

  /// Legacy bar values fallback when [hourlyActivity] and [dailyActivity] are empty.
  final List<double> values;
  final List<HourlyActivityPoint> hourlyActivity;
  final List<DailyActivityPoint> dailyActivity;
  final int selectedHour;
  final ValueChanged<int>? onHourChanged;

  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _electricBlue = Color(0xFF3B82F6);
  static const Color _signalGreen = Color(0xFF4AE176);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _textMuted = Color(0xFF958EA0);

  @override
  Widget build(BuildContext context) {
    if (hourlyActivity.isNotEmpty) {
      return _buildCircadianAreaChart(context);
    }
    if (dailyActivity.isNotEmpty) {
      return _buildDailyBarChart();
    }
    return _buildLegacyBarChart();
  }

  Widget _buildCircadianAreaChart(BuildContext context) {
    final safeIndex = selectedHour.clamp(0, hourlyActivity.length - 1);
    final activePoint = hourlyActivity[safeIndex];
    final maxMinutes = hourlyActivity.fold<int>(
      0,
      (prev, item) => math.max(prev, item.minutes),
    );
    final maxPlays = hourlyActivity.fold<int>(
      0,
      (prev, item) => math.max(prev, item.playCount),
    );

    final normalized = hourlyActivity
        .map((bucket) {
          if (maxMinutes > 0) {
            return (bucket.minutes / maxMinutes).clamp(0.0, 1.0);
          }
          if (maxPlays > 0) {
            return (bucket.playCount / maxPlays).clamp(0.0, 1.0);
          }
          return 0.0;
        })
        .toList(growable: false);

    final headlineValue = activePoint.playCount == 0
        ? '0 min'
        : (activePoint.averageBpm != null
              ? '${activePoint.averageBpm} BPM'
              : '${activePoint.minutes} min');
    final detailLine = activePoint.playCount == 0
        ? 'No plays recorded at this hour'
        : '${activePoint.minutes} min • ${activePoint.playCount} ${activePoint.playCount == 1 ? 'play' : 'plays'}'
              '${activePoint.topGenre != null ? ' • ${activePoint.topGenre}' : ''}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          key: const Key('insights_hourly_readout'),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: _surfaceHigh,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 18,
                color: _primaryViolet,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  activePoint.timeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.titleSmall.copyWith(
                    color: _textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      headlineValue,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.titleSmall.copyWith(
                        color: _primaryViolet,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      detailLine,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.bodySmall.copyWith(
                        color: _textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
          height: 150,
          width: double.infinity,
          decoration: BoxDecoration(
            color: _surfaceLowest,
            borderRadius: BorderRadius.circular(10),
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            painter: _CircadianCurvePainter(
              normalizedPoints: normalized,
              selectedIndex: safeIndex,
              lineColor: _primaryViolet,
              secondaryGradientColor: _electricBlue,
              peakColor: _signalGreen,
            ),
            child: const SizedBox.expand(),
          ),
        ),
        if (onHourChanged != null)
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              activeTrackColor: _primaryViolet,
              inactiveTrackColor: _surfaceHigh,
              thumbColor: _primaryViolet,
              overlayColor: _primaryViolet.withValues(alpha: 0.16),
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            ),
            child: Slider(
              key: const Key('insights_circadian_slider'),
              min: 0,
              max: (hourlyActivity.length - 1).toDouble(),
              divisions: hourlyActivity.length - 1,
              value: safeIndex.toDouble(),
              onChanged: (v) => onHourChanged!(v.round()),
            ),
          )
        else
          const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '00:00',
              style: AppTextStyles.labelSmall.copyWith(color: _textMuted),
            ),
            Text(
              '06:00',
              style: AppTextStyles.labelSmall.copyWith(color: _textMuted),
            ),
            Text(
              '12:00',
              style: AppTextStyles.labelSmall.copyWith(color: _textSecondary),
            ),
            Text(
              '18:00',
              style: AppTextStyles.labelSmall.copyWith(color: _textMuted),
            ),
            Text(
              '23:00',
              style: AppTextStyles.labelSmall.copyWith(color: _textMuted),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDailyBarChart() {
    final maxMinutes = dailyActivity.fold<int>(
      1,
      (prev, item) => math.max(prev, item.minutes),
    );
    return Container(
      height: 156,
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
      decoration: BoxDecoration(
        color: _surfaceLowest,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: dailyActivity.map((day) {
          final fraction = day.minutes <= 0
              ? 0.04
              : (day.minutes / maxMinutes).clamp(0.08, 1.0);
          final isZero = day.minutes == 0;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!isZero)
                    Text(
                      '${day.minutes}m',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.labelSmall.copyWith(
                        color: _textSecondary,
                        fontSize: 9,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: fraction,
                        widthFactor: 0.72,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            gradient: isZero
                                ? null
                                : const LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [_primaryViolet, _electricBlue],
                                  ),
                            color: isZero ? _surfaceHigh : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    day.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.labelSmall.copyWith(
                      color: _textMuted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildLegacyBarChart() {
    if (values.isEmpty) {
      return Container(
        height: 140,
        padding: const EdgeInsets.all(AppDimensions.md),
        decoration: BoxDecoration(
          color: _surfaceLowest,
          borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
        ),
        alignment: Alignment.center,
        child: Text(
          'No activity recorded yet',
          style: AppTextStyles.bodySmall.copyWith(color: _textMuted),
        ),
      );
    }
    final maxVal = values.fold<double>(1.0, math.max);
    return Container(
      height: 140,
      padding: const EdgeInsets.all(AppDimensions.md),
      decoration: BoxDecoration(
        color: _surfaceLowest,
        borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: values.map((v) {
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: FractionallySizedBox(
                heightFactor: (v / maxVal).clamp(0.05, 1.0),
                child: Container(
                  decoration: BoxDecoration(
                    color: _primaryViolet,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _CircadianCurvePainter extends CustomPainter {
  const _CircadianCurvePainter({
    required this.normalizedPoints,
    required this.selectedIndex,
    required this.lineColor,
    required this.secondaryGradientColor,
    required this.peakColor,
  });

  final List<double> normalizedPoints;
  final int selectedIndex;
  final Color lineColor;
  final Color secondaryGradientColor;
  final Color peakColor;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF958EA0).withValues(alpha: 0.14)
      ..strokeWidth = 1;
    const rows = 4;
    for (var i = 1; i < rows; i++) {
      final y = (size.height / rows) * i;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    if (normalizedPoints.length < 2) return;

    const topPadding = 18.0;
    const bottomPadding = 16.0;
    final usableHeight = (size.height - topPadding - bottomPadding).clamp(
      10.0,
      size.height,
    );
    final stepX = size.width / (normalizedPoints.length - 1);

    final offsets = <Offset>[];
    for (var i = 0; i < normalizedPoints.length; i++) {
      final x = i * stepX;
      final y =
          size.height - bottomPadding - (normalizedPoints[i] * usableHeight);
      offsets.add(Offset(x, y));
    }

    final linePath = Path()..moveTo(offsets.first.dx, offsets.first.dy);
    for (var i = 0; i < offsets.length - 1; i++) {
      final p0 = offsets[i];
      final p1 = offsets[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final areaPath = Path.from(linePath)
      ..lineTo(offsets.last.dx, size.height)
      ..lineTo(offsets.first.dx, size.height)
      ..close();

    final areaPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.42),
          secondaryGradientColor.withValues(alpha: 0.14),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(areaPath, areaPaint);

    final strokePaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, strokePaint);

    // Draw vertical scrubber indicator at selectedIndex
    final sel = offsets[selectedIndex.clamp(0, offsets.length - 1)];
    final scrubLinePaint = Paint()
      ..color = lineColor.withValues(alpha: 0.7)
      ..strokeWidth = 1.5;
    canvas.drawLine(
      Offset(sel.dx, 0),
      Offset(sel.dx, size.height),
      scrubLinePaint,
    );

    // Highlight active point
    canvas.drawCircle(sel, 5.5, Paint()..color = lineColor);
    canvas.drawCircle(sel, 2.5, Paint()..color = const Color(0xFF13121C));
  }

  @override
  bool shouldRepaint(covariant _CircadianCurvePainter oldDelegate) {
    return oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.normalizedPoints != normalizedPoints;
  }
}
