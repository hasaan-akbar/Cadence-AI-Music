import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../models/playlist_generation_model.dart';
import 'mood_selector.dart';
import 'playlist_duration_selector.dart';

/// Combined Synthesis Tuning Panel matching Stitch
/// `cadence_ai_ai_playlist_generator` (Mood, Target Architecture, Energy Arc
/// curves, Discovery/Novelty balance slider, and Acoustic Precision Filters).
class PlaylistGenerationOptions extends StatelessWidget {
  const PlaylistGenerationOptions({
    super.key,
    this.selectedMood = 'Focus',
    this.selectedMoods = const <String>[],
    this.durationMinutes = 60,
    this.targetTrackCount,
    this.energyArc = PlaylistEnergyArc.steady,
    this.noveltyRatio = 70,
    this.losslessOnly = false,
    this.instrumentalOnly = false,
    this.customStemsOnly = false,
    this.acousticSummary,
    this.enabled = true,
    this.onMoodSelected,
    this.onOpenMoodAcousticCalibration,
    this.onDurationPresetSelected,
    this.onDurationChanged,
    this.onEnergyArcChanged,
    this.onNoveltyChanged,
    this.onToggleLossless,
    this.onToggleInstrumental,
    this.onToggleCustomStems,
  });

  final String selectedMood;
  final List<String> selectedMoods;
  final int durationMinutes;
  final int? targetTrackCount;
  final PlaylistEnergyArc energyArc;
  final int noveltyRatio;
  final bool losslessOnly;
  final bool instrumentalOnly;
  final bool customStemsOnly;
  final String? acousticSummary;
  final bool enabled;
  final ValueChanged<String>? onMoodSelected;
  final VoidCallback? onOpenMoodAcousticCalibration;
  final void Function(int minutes, int trackCount)? onDurationPresetSelected;
  final ValueChanged<int>? onDurationChanged;
  final ValueChanged<PlaylistEnergyArc>? onEnergyArcChanged;
  final ValueChanged<int>? onNoveltyChanged;
  final VoidCallback? onToggleLossless;
  final VoidCallback? onToggleInstrumental;
  final VoidCallback? onToggleCustomStems;

  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _primaryContainer = Color(0xFFA078FF);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  @override
  Widget build(BuildContext context) {
    final familiarRatio = (100 - noveltyRatio).clamp(0, 100);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Mood Selection + Mood & Acoustic Calibration link
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Target Mood',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _textPrimary,
                ),
              ),
              if (onOpenMoodAcousticCalibration != null)
                TextButton.icon(
                  key: const Key('ai_playlist_open_mood_acoustic'),
                  style: TextButton.styleFrom(
                    foregroundColor: _primaryViolet,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  onPressed: enabled ? onOpenMoodAcousticCalibration : null,
                  icon: const Icon(Icons.tune_rounded, size: 14),
                  label: const Text(
                    'Mood & Acoustics',
                    style: TextStyle(
                      fontFamily: AppFonts.interactive,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else
                Text(
                  selectedMood,
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: _primaryViolet,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          MoodSelector(
            selectedMood: selectedMood,
            selectedMoods: selectedMoods.isNotEmpty ? selectedMoods : null,
            enabled: enabled,
            onMoodSelected: onMoodSelected,
          ),
          if (acousticSummary != null && acousticSummary!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              key: const Key('ai_playlist_acoustic_summary_badge'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _surfaceLowest,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _borderColor),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.graphic_eq_rounded,
                    size: 14,
                    color: _secondaryBlue,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      acousticSummary!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: _textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),

          // Target Architecture (Duration & Track Count)
          PlaylistDurationSelector(
            minutes: durationMinutes,
            targetTrackCount: targetTrackCount,
            enabled: enabled,
            onPresetSelected: onDurationPresetSelected,
            onChanged: onDurationChanged,
          ),
          const SizedBox(height: 16),

          // Cadence Energy Arc Selector
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Cadence Energy Arc',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _textPrimary,
                ),
              ),
              Text(
                '${energyArc.label} Selected',
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _primaryViolet,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: PlaylistEnergyArc.values
                .map((arc) {
                  final selected = arc == energyArc;
                  return Expanded(
                    child: Padding(
                      padding: EdgeInsets.only(
                        right: arc != PlaylistEnergyArc.values.last ? 8 : 0,
                      ),
                      child: Material(
                        color: selected ? _surfaceHigh : _surfaceLowest,
                        borderRadius: BorderRadius.circular(10),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('ai_playlist_arc_${arc.apiValue}'),
                          onTap: enabled
                              ? () => onEnergyArcChanged?.call(arc)
                              : null,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: selected
                                  ? _primaryViolet.withValues(alpha: 0.08)
                                  : Colors.transparent,
                              border: Border.all(
                                color: selected ? _primaryViolet : _borderColor,
                              ),
                            ),
                            child: Column(
                              children: [
                                SizedBox(
                                  height: 26,
                                  width: double.infinity,
                                  child: CustomPaint(
                                    painter: _EnergyArcCurvePainter(
                                      arc: arc,
                                      color: selected
                                          ? _primaryViolet
                                          : _outline,
                                      strokeWidth: selected ? 2.4 : 1.8,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  arc.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: AppFonts.interactive,
                                    fontSize: 10.5,
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: selected
                                        ? _primaryViolet
                                        : _textSecondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: selected
                                        ? _primaryViolet
                                        : Colors.transparent,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                })
                .toList(growable: false),
          ),
          const SizedBox(height: 18),

          // Synthesis Horizon / Discovery Balance Slider
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Discovery Balance',
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: _textPrimary,
                ),
              ),
              Text(
                '$noveltyRatio% Discovery',
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _secondaryBlue,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 5,
              activeTrackColor: _primaryContainer,
              inactiveTrackColor: _surfaceLowest,
              thumbColor: _textPrimary,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 15),
            ),
            child: Slider(
              key: const Key('ai_playlist_novelty_slider'),
              value: noveltyRatio.clamp(0, 100).toDouble(),
              min: 0,
              max: 100,
              divisions: 10,
              label: '$noveltyRatio%',
              onChanged: enabled && onNoveltyChanged != null
                  ? (v) => onNoveltyChanged!(v.round())
                  : null,
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Familiar Anchors ($familiarRatio%)',
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 10.5,
                  color: _outline,
                ),
              ),
              Text(
                'New Discovery ($noveltyRatio%)',
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: _primaryViolet,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Acoustic Precision Filters
          const Text(
            'Acoustic Precision Filters',
            style: TextStyle(
              fontFamily: AppFonts.interactive,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: _textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _FilterPill(
                key: const Key('ai_playlist_filter_lossless'),
                label: 'Lossless Preferred',
                selected: losslessOnly,
                enabled: enabled,
                onTap: onToggleLossless,
              ),
              _FilterPill(
                key: const Key('ai_playlist_filter_instrumental'),
                label: 'Instrumental Only',
                selected: instrumentalOnly,
                enabled: enabled,
                onTap: onToggleInstrumental,
              ),
              _FilterPill(
                key: const Key('ai_playlist_filter_stems'),
                label: 'Stem-Ready Only (Preview)',
                selected: customStemsOnly,
                enabled: enabled,
                onTap: onToggleCustomStems,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    this.onTap,
  });

  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? const Color(0xFFA078FF) : const Color(0xFF292933);
    final fg = selected ? const Color(0xFF3C0091) : const Color(0xFFCBC3D7);

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? Icons.check_rounded : Icons.add_rounded,
                size: 15,
                color: fg,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontFamily: AppFonts.interactive,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EnergyArcCurvePainter extends CustomPainter {
  const _EnergyArcCurvePainter({
    required this.arc,
    required this.color,
    required this.strokeWidth,
  });

  final PlaylistEnergyArc arc;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    final w = size.width;
    final h = size.height;
    final path = Path();

    switch (arc) {
      case PlaylistEnergyArc.steady:
        path.moveTo(0, h * 0.5);
        path.cubicTo(w * 0.25, h * 0.44, w * 0.55, h * 0.56, w, h * 0.5);
      case PlaylistEnergyArc.rising:
        path.moveTo(0, h * 0.85);
        path.cubicTo(w * 0.35, h * 0.8, w * 0.55, h * 0.2, w * 0.72, h * 0.22);
        path.cubicTo(w * 0.84, h * 0.24, w * 0.92, h * 0.62, w, h * 0.74);
      case PlaylistEnergyArc.descending:
        path.moveTo(0, h * 0.22);
        path.cubicTo(w * 0.3, h * 0.26, w * 0.55, h * 0.72, w, h * 0.88);
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _EnergyArcCurvePainter oldDelegate) {
    return oldDelegate.arc != arc ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
