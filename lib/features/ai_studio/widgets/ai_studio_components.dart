import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/studio_settings_model.dart';

/// Displays a single labeled acoustic taste percentage bar in AI Studio.
class TasteMetricRow extends StatelessWidget {
  const TasteMetricRow({
    super.key,
    required this.label,
    required this.percent,
    required this.color,
  });

  final String label;
  final int percent;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final clamped = percent.clamp(0, 100);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontFamily: AppFonts.primary,
                color: Color(0xFFE4E1EE),
                fontSize: 12,
              ),
            ),
            Text(
              '$clamped%',
              style: TextStyle(
                fontFamily: AppFonts.interactive,
                color: color,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            minHeight: 4,
            value: clamped / 100.0,
            backgroundColor: const Color(0xFF34343E),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
      ],
    );
  }
}

/// Renders the hexagonal acoustic taste radar visualization for AI Studio.
class AcousticRadarPainter extends CustomPainter {
  const AcousticRadarPainter({
    required this.hasData,
    required this.melodic,
    required this.electronic,
    required this.harmonic,
  });

  final bool hasData;
  final double melodic;
  final double electronic;
  final double harmonic;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = (math.min(size.width, size.height) / 2) - 6;

    final guidePaint = Paint()
      ..color = const Color(0xFF34343E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (final scale in const <double>[1.0, 0.66, 0.34]) {
      canvas.drawPath(_hexagon(center, maxRadius * scale), guidePaint);
    }

    if (!hasData) return;

    final values = <double>[
      melodic.clamp(0.18, 1.0),
      electronic.clamp(0.18, 1.0),
      harmonic.clamp(0.18, 1.0),
      ((melodic + harmonic) / 2).clamp(0.18, 1.0),
      ((electronic + melodic) / 2).clamp(0.18, 1.0),
      ((harmonic + electronic) / 2).clamp(0.18, 1.0),
    ];

    final dataPath = Path();
    for (var i = 0; i < 6; i++) {
      final angle = (-math.pi / 2) + (i * math.pi / 3);
      final r = maxRadius * values[i];
      final pt = Offset(
        center.dx + r * math.cos(angle),
        center.dy + r * math.sin(angle),
      );
      if (i == 0) {
        dataPath.moveTo(pt.dx, pt.dy);
      } else {
        dataPath.lineTo(pt.dx, pt.dy);
      }
    }
    dataPath.close();

    canvas.drawPath(
      dataPath,
      Paint()
        ..color = const Color(0xFFD0BCFF).withValues(alpha: 0.25)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      dataPath,
      Paint()
        ..color = const Color(0xFFD0BCFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
  }

  Path _hexagon(Offset center, double radius) {
    final path = Path();
    for (var i = 0; i < 6; i++) {
      final angle = (-math.pi / 2) + (i * math.pi / 3);
      final pt = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    path.close();
    return path;
  }

  @override
  bool shouldRepaint(covariant AcousticRadarPainter oldDelegate) {
    return oldDelegate.hasData != hasData ||
        oldDelegate.melodic != melodic ||
        oldDelegate.electronic != electronic ||
        oldDelegate.harmonic != harmonic;
  }
}

/// Displays a completed, in-progress, or failed AI Studio session task card.
class StudioTaskCard extends StatelessWidget {
  const StudioTaskCard({
    super.key,
    required this.task,
    required this.isPlaying,
    required this.onRemix,
    required this.onDelete,
    this.onPlay,
  });

  final StudioTaskModel task;
  final bool isPlaying;
  final VoidCallback onRemix;
  final VoidCallback onDelete;
  final VoidCallback? onPlay;

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _errorColor = Color(0xFFFFB4AB);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _outline = Color(0xFF958EA0);

  @override
  Widget build(BuildContext context) {
    final statusColor = task.isCompleted
        ? _tertiaryGreen
        : (task.isFailed ? _errorColor : _secondaryBlue);
    final statusLabel = task.isCompleted
        ? 'Completed'
        : (task.isFailed ? 'Failed' : task.status);

    return Container(
      key: Key('studio_task_card_${task.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _borderColor.withValues(alpha: 0.75)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PlaylistCover(
                coverUrl: task.artworkUrl,
                size: 46,
                borderRadius: 9,
                isAiGenerated: true,
                seedKey: task.id,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.primary,
                        color: _textPrimary,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$statusLabel • ${task.bpm} BPM • ${task.musicalKey}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              if (onPlay != null) ...[
                Material(
                  color: isPlaying ? _primaryViolet : _surfaceVariant,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: Key('studio_task_play_${task.id}'),
                    onTap: onPlay,
                    child: SizedBox(
                      width: 34,
                      height: 34,
                      child: Icon(
                        isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        size: 19,
                        color: isPlaying ? _onPrimary : _primaryViolet,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Material(
                color: _surfaceHigh,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: Key('studio_task_remix_${task.id}'),
                  onTap: onRemix,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.restart_alt_rounded,
                          size: 15,
                          color: _primaryViolet,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Remix',
                          style: TextStyle(
                            fontFamily: AppFonts.interactive,
                            color: _textPrimary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              IconButton(
                key: Key('studio_task_delete_${task.id}'),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                tooltip: 'Delete session',
                onPressed: onDelete,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: _outline,
                ),
              ),
            ],
          ),
          if (task.errorMessage != null && task.isFailed) ...[
            const SizedBox(height: 6),
            Text(
              task.errorMessage!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _errorColor, fontSize: 11.5),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ...task.moods.map((m) => StudioTagChip(label: m)),
              StudioTagChip(label: '${task.durationSeconds}s'),
              if (task.provider != 'unconfigured')
                StudioTagChip(label: task.provider),
            ],
          ),
        ],
      ),
    );
  }
}

/// Compact pill badge used inside [StudioTaskCard].
class StudioTagChip extends StatelessWidget {
  const StudioTagChip({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF34343E),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontFamily: AppFonts.interactive,
          color: Color(0xFFCBC3D7),
          fontSize: 10,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
