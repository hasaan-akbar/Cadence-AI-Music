import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../models/radio_station_model.dart';
import 'radio_station_card.dart';

/// Editorial section grouping AI Radio stations under a titled header, rendered
/// either as a vertical list of full cards or a horizontal carousel of compact
/// Artist & Seed Radio cards.
class RadioCategorySection extends StatelessWidget {
  const RadioCategorySection({
    super.key,
    required this.title,
    required this.stations,
    this.icon = Icons.sensors_rounded,
    this.iconColor = const Color(0xFFADC6FF),
    this.trailingLabel,
    this.actionLabel,
    this.onActionTap,
    this.horizontal = false,
    this.activeStationId,
    this.isPlayerPlaying = false,
    this.tuningStationId,
    this.onStationTap,
    this.onPlayTap,
    this.onDeleteTap,
  });

  final String title;
  final List<RadioStationModel> stations;
  final IconData icon;
  final Color iconColor;
  final String? trailingLabel;
  final String? actionLabel;
  final VoidCallback? onActionTap;
  final bool horizontal;
  final String? activeStationId;
  final bool isPlayerPlaying;
  final String? tuningStationId;
  final ValueChanged<RadioStationModel>? onStationTap;
  final ValueChanged<RadioStationModel>? onPlayTap;
  final ValueChanged<RadioStationModel>? onDeleteTap;

  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _primaryViolet = Color(0xFFD0BCFF);

  @override
  Widget build(BuildContext context) {
    if (stations.isEmpty) {
      return const SizedBox.shrink();
    }

    final resolvedTrailing =
        trailingLabel ??
        '${stations.length} ${stations.length == 1 ? 'Station' : 'Stations'}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: AppFonts.primary,
                  color: _textPrimary,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (actionLabel != null && onActionTap != null)
              TextButton(
                onPressed: onActionTap,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  actionLabel!.toUpperCase(),
                  style: const TextStyle(
                    fontFamily: AppFonts.interactive,
                    color: _primaryViolet,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                  ),
                ),
              )
            else
              Text(
                resolvedTrailing,
                style: const TextStyle(
                  fontFamily: AppFonts.interactive,
                  color: _textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (horizontal)
          SizedBox(
            height: 214,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: stations.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final station = stations[index];
                final isActive = activeStationId == station.id;
                return RadioStationCard(
                  station: station,
                  compact: true,
                  isActive: isActive,
                  isPlaying: isActive && isPlayerPlaying,
                  isTuning: tuningStationId == station.id,
                  onTap: onStationTap != null
                      ? () => onStationTap!(station)
                      : null,
                  onPlayTap: onPlayTap != null
                      ? () => onPlayTap!(station)
                      : null,
                );
              },
            ),
          )
        else
          Column(
            children: List<Widget>.generate(stations.length, (index) {
              final station = stations[index];
              final isActive = activeStationId == station.id;
              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == stations.length - 1 ? 0 : 10,
                ),
                child: RadioStationCard(
                  station: station,
                  compact: false,
                  isActive: isActive,
                  isPlaying: isActive && isPlayerPlaying,
                  isTuning: tuningStationId == station.id,
                  onTap: onStationTap != null
                      ? () => onStationTap!(station)
                      : null,
                  onPlayTap: onPlayTap != null
                      ? () => onPlayTap!(station)
                      : null,
                  onDeleteTap: station.isOwned && onDeleteTap != null
                      ? () => onDeleteTap!(station)
                      : null,
                ),
              );
            }),
          ),
      ],
    );
  }
}
