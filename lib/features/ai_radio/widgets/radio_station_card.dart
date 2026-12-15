import 'package:flutter/material.dart';

import '../../../core/theme/app_text_styles.dart';
import '../../playlists/widgets/playlist_cover.dart';
import '../models/radio_station_model.dart';

/// Displays an AI Radio station in either:
/// - full-width card layout ([compact] = `false`) for Curated, Focus,
///   Generative, and Custom stations, or
/// - compact vertical carousel card ([compact] = `true`) for Artist & Seed
///   Radios.
///
/// Matches Stitch `cadence_ai_ai_radio_stations` and `DESIGN.md` while strictly
/// displaying real station metadata (track count, BPM range, category/tag)
/// without fabricated listener telemetry.
class RadioStationCard extends StatelessWidget {
  const RadioStationCard({
    super.key,
    required this.station,
    this.compact = false,
    this.isActive = false,
    this.isPlaying = false,
    this.isTuning = false,
    this.onTap,
    this.onPlayTap,
    this.onDeleteTap,
  });

  final RadioStationModel station;
  final bool compact;
  final bool isActive;
  final bool isPlaying;
  final bool isTuning;
  final VoidCallback? onTap;
  final VoidCallback? onPlayTap;
  final VoidCallback? onDeleteTap;

  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceLowest = Color(0xFF0D0D16);
  static const Color _surfaceVariant = Color(0xFF34343E);
  static const Color _borderColor = Color(0xFF28283F);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _secondaryBlue = Color(0xFFADC6FF);
  static const Color _tertiaryGreen = Color(0xFF4AE176);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);
  static const Color _outline = Color(0xFF958EA0);

  @override
  Widget build(BuildContext context) {
    return compact ? _buildCompactCard(context) : _buildFullCard(context);
  }

  Widget _buildFullCard(BuildContext context) {
    final accentColor = _categoryAccentColor(station.category);
    final trackCount = station.resolvedTrackCount;
    final bpmLabel = station.bpmRangeLabel;
    final badgeText = (station.tagLabel?.trim().isNotEmpty == true)
        ? station.tagLabel!.trim()
        : station.displayCategoryLabel;
    final subtitle = (station.description?.trim().isNotEmpty == true)
        ? station.description!.trim()
        : (station.seedPrompt?.trim().isNotEmpty == true
              ? station.seedPrompt!.trim()
              : station.displayCategoryLabel);

    return Material(
      color: isActive ? _surfaceHigh : _surfaceContainer,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('radio_station_card_${station.id}'),
        onTap: onTap ?? onPlayTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive
                  ? _primaryViolet.withValues(alpha: 0.55)
                  : _borderColor.withValues(alpha: 0.7),
              width: 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StationArtwork(
                    station: station,
                    size: 48,
                    borderRadius: 11,
                    icon: _categoryIcon(station.category),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          station.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppFonts.primary,
                            color: _textPrimary,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppFonts.primary,
                            color: _textSecondary,
                            fontSize: 12.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (station.isOwned && onDeleteTap != null) ...[
                    const SizedBox(width: 4),
                    Tooltip(
                      message: 'Delete custom station',
                      child: InkWell(
                        key: Key('radio_delete_${station.id}'),
                        customBorder: const CircleBorder(),
                        onTap: onDeleteTap,
                        child: const SizedBox(
                          width: 36,
                          height: 36,
                          child: Icon(
                            Icons.delete_outline_rounded,
                            size: 19,
                            color: _outline,
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 6),
                  _PlayActionButton(
                    key: Key('radio_play_${station.id}'),
                    isActive: isActive,
                    isPlaying: isPlaying,
                    isTuning: isTuning,
                    stationName: station.name,
                    onTap: onPlayTap ?? onTap,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isActive && isPlaying
                          ? _tertiaryGreen
                          : (isActive ? _primaryViolet : _outline),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      trackCount > 0
                          ? '$trackCount ${trackCount == 1 ? 'track' : 'tracks'}'
                          : 'On-demand rotation',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: isActive && isPlaying
                            ? _tertiaryGreen
                            : _textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (bpmLabel != null) ...[
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '•',
                        style: TextStyle(color: _outline, fontSize: 11),
                      ),
                    ),
                    Text(
                      bpmLabel,
                      style: const TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: _outline,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  const Spacer(),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      badgeText.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppFonts.interactive,
                        color: accentColor,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactCard(BuildContext context) {
    final badgeLabel = (station.tagLabel?.trim().isNotEmpty == true)
        ? station.tagLabel!.trim()
        : (station.bpmRangeLabel ??
              (station.resolvedTrackCount > 0
                  ? '${station.resolvedTrackCount} tracks'
                  : 'Artist Radio'));
    final subtitle = (station.description?.trim().isNotEmpty == true)
        ? station.description!.trim()
        : (station.genres.isNotEmpty
              ? station.genres.take(2).join(' • ')
              : 'Artist & Seed Radio');

    return SizedBox(
      width: 158,
      child: Material(
        color: isActive ? _surfaceHigh : _surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('radio_station_card_${station.id}'),
          onTap: onTap ?? onPlayTap,
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isActive
                    ? _primaryViolet.withValues(alpha: 0.55)
                    : _borderColor.withValues(alpha: 0.65),
                width: 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AspectRatio(
                  aspectRatio: 1,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        PlaylistCover(
                          coverUrl: station.coverUrl,
                          size: 142,
                          borderRadius: 10,
                          isAiGenerated: true,
                          seedKey: station.id.isNotEmpty
                              ? station.id
                              : station.name,
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: <Color>[
                                Colors.transparent,
                                _surfaceLowest.withValues(alpha: 0.85),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          left: 6,
                          right: 40,
                          bottom: 6,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: _surfaceLowest.withValues(alpha: 0.78),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.graphic_eq_rounded,
                                  size: 11,
                                  color: isActive && isPlaying
                                      ? _tertiaryGreen
                                      : _secondaryBlue,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    badgeLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: AppFonts.interactive,
                                      color: _textPrimary,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Positioned(
                          right: 6,
                          bottom: 6,
                          child: _PlayActionButton(
                            key: Key('radio_play_${station.id}'),
                            size: 30,
                            iconSize: 17,
                            isActive: isActive,
                            isPlaying: isPlaying,
                            isTuning: isTuning,
                            stationName: station.name,
                            onTap: onPlayTap ?? onTap,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  station.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    color: _textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppFonts.primary,
                    color: _textSecondary,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'focus':
        return Icons.psychology_rounded;
      case 'generative':
        return Icons.waves_rounded;
      case 'artist_radio':
        return Icons.radio_rounded;
      case 'custom':
        return Icons.auto_awesome_rounded;
      default:
        return Icons.graphic_eq_rounded;
    }
  }

  Color _categoryAccentColor(String category) {
    switch (category) {
      case 'focus':
      case 'artist_radio':
        return _secondaryBlue;
      case 'custom':
        return _tertiaryGreen;
      default:
        return _primaryViolet;
    }
  }
}

class _StationArtwork extends StatelessWidget {
  const _StationArtwork({
    required this.station,
    required this.size,
    required this.borderRadius,
    required this.icon,
  });

  final RadioStationModel station;
  final double size;
  final double borderRadius;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          PlaylistCover(
            coverUrl: station.coverUrl,
            size: size,
            borderRadius: borderRadius,
            isAiGenerated: true,
            seedKey: station.id.isNotEmpty ? station.id : station.name,
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              color: Colors.black.withValues(alpha: 0.24),
            ),
            child: Center(
              child: Icon(
                icon,
                size: 20,
                color: const Color(0xFFE4E1EE).withValues(alpha: 0.92),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayActionButton extends StatelessWidget {
  const _PlayActionButton({
    super.key,
    required this.isActive,
    required this.isPlaying,
    required this.isTuning,
    required this.stationName,
    this.size = 40,
    this.iconSize = 22,
    this.onTap,
  });

  final bool isActive;
  final bool isPlaying;
  final bool isTuning;
  final String stationName;
  final double size;
  final double iconSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final highlighted = isActive && (isPlaying || isTuning);
    final bgColor = highlighted
        ? RadioStationCard._primaryViolet
        : RadioStationCard._surfaceVariant;
    final fgColor = highlighted
        ? RadioStationCard._onPrimary
        : RadioStationCard._primaryViolet;

    return Tooltip(
      message: isPlaying ? 'Pause $stationName' : 'Play $stationName',
      child: Material(
        color: bgColor,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: isTuning ? null : onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Center(
              child: isTuning
                  ? SizedBox(
                      width: iconSize * 0.78,
                      height: iconSize * 0.78,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: fgColor,
                      ),
                    )
                  : Icon(
                      isActive && isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: iconSize,
                      color: fgColor,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
