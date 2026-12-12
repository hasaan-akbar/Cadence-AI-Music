import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../models/discovery_radar_model.dart';

/// Flutter-native interactive 2D Sonic Topology & Polar Radar canvas
/// (SRS Screen 42, Stitch `cadence_ai_sonic_discovery_radar`).
class SonicRadarMap extends StatelessWidget {
  const SonicRadarMap({
    super.key,
    required this.nodes,
    required this.edges,
    required this.highlightedNode,
    required this.activeCluster,
    required this.isPolarRadarView,
    required this.onToggleView,
    required this.onNodeTap,
    required this.onExploreCluster,
    required this.onClearCluster,
    this.expanded = false,
  });

  final List<RadarTopologyNode> nodes;
  final List<RadarTopologyEdge> edges;
  final RadarTopologyNode? highlightedNode;
  final String? activeCluster;
  final bool isPolarRadarView;
  final VoidCallback onToggleView;
  final ValueChanged<RadarTopologyNode> onNodeTap;
  final ValueChanged<RadarTopologyNode> onExploreCluster;
  final VoidCallback onClearCluster;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final canvasBg = isDark ? const Color(0xFF1B1B24) : AppColors.cardLight;
    final borderColor = isDark
        ? const Color(0xFF28283F)
        : AppColors.borderLight;
    final barBg = isDark
        ? const Color(0xFF1F1F28).withValues(alpha: 0.94)
        : theme.colorScheme.surface.withValues(alpha: 0.96);

    final active = highlightedNode ?? (nodes.isNotEmpty ? nodes.first : null);
    final isFilteringActive =
        active != null &&
        activeCluster != null &&
        activeCluster!.toLowerCase() == active.label.toLowerCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Section Header
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sonic Topology Map',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Semantic distance across your catalog genres & preferences',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppDimensions.sm),
            TextButton.icon(
              onPressed: onToggleView,
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFFD0BCFF),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: Icon(
                isPolarRadarView ? Icons.hub_outlined : Icons.radar_rounded,
                size: 16,
              ),
              label: Text(
                isPolarRadarView ? 'CONSTELLATION' : 'RADAR VIEW',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: const Color(0xFFD0BCFF),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDimensions.sm),

        // Interactive Radar / Constellation Canvas
        Container(
          height: expanded ? 320 : 252,
          decoration: BoxDecoration(
            color: canvasBg,
            borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
            border: Border.all(color: borderColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: nodes.isEmpty
              ? Center(
                  child: Text(
                    'No genre clusters available for the current filter.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    const bottomBannerReserve = 66.0;
                    final plotSize = Size(
                      constraints.maxWidth,
                      math.max(
                        120.0,
                        constraints.maxHeight - bottomBannerReserve,
                      ),
                    );
                    final positions = _computeNodePositions(nodes, plotSize);

                    return Stack(
                      children: [
                        // Native Vector Grid, Polar Rings & Constellation Edges
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _SonicRadarPainter(
                              plotSize: plotSize,
                              nodes: nodes,
                              edges: edges,
                              positions: positions,
                              highlightedNodeId: active?.id,
                              isPolarRadarView: isPolarRadarView,
                              isDark: isDark,
                            ),
                          ),
                        ),

                        // Center Origin Marker in Polar Radar View
                        if (isPolarRadarView)
                          Positioned(
                            left: plotSize.width / 2 - 16,
                            top: plotSize.height / 2 - 10,
                            child: IgnorePointer(
                              child: Container(
                                width: 32,
                                height: 20,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF0D0D16)
                                            .withValues(alpha: 0.85)
                                      : theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(
                                    AppDimensions.radiusFull,
                                  ),
                                  border: Border.all(
                                    color: const Color(0xFF8B5CF6)
                                        .withValues(alpha: 0.45),
                                  ),
                                ),
                                child: Text(
                                  'YOU',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 8,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFFD0BCFF),
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                            ),
                          ),

                        // Interactive Plotted Cluster Nodes
                        for (final node in nodes)
                          if (positions.containsKey(node.id))
                            _RadarNodeMarker(
                              key: ValueKey<String>('radar_node_${node.id}'),
                              node: node,
                              center: positions[node.id]!,
                              maxWidth: plotSize.width,
                              isSelected: active?.id == node.id,
                              isDark: isDark,
                              onTap: () => onNodeTap(node),
                            ),

                        // Bottom Interactive Cluster Action Banner
                        if (active != null)
                          Positioned(
                            left: 10,
                            right: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: barBg,
                                borderRadius: BorderRadius.circular(
                                  AppDimensions.radiusSm + 2,
                                ),
                                border: Border.all(color: borderColor),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _accentColor(active.accent),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '${active.label} • '
                                          '${active.trackCount} '
                                          '${active.trackCount == 1 ? 'track' : 'tracks'} linked',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color:
                                                    theme.colorScheme.onSurface,
                                                fontWeight: FontWeight.w600,
                                              ),
                                        ),
                                        Text(
                                          <String>[
                                            active.reason,
                                            if (active.averageBpm != null)
                                              '~${active.averageBpm} BPM',
                                          ].join(' • '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                                fontSize: 10,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  FilledButton(
                                    onPressed: isFilteringActive
                                        ? onClearCluster
                                        : () => onExploreCluster(active),
                                    style: FilledButton.styleFrom(
                                      backgroundColor: isFilteringActive
                                          ? const Color(0xFF34343E)
                                          : const Color(0xFFA078FF),
                                      foregroundColor: isFilteringActive
                                          ? const Color(0xFFE4E1EE)
                                          : const Color(0xFF3C0091),
                                      minimumSize: const Size(0, 32),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 6,
                                      ),
                                      tapTargetSize:
                                          MaterialTapTargetSize.shrinkWrap,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(
                                          AppDimensions.radiusSm,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      isFilteringActive
                                          ? 'Show All'
                                          : 'Explore Cluster',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: isFilteringActive
                                                ? const Color(0xFFE4E1EE)
                                                : const Color(0xFF3C0091),
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  static Map<String, Offset> _computeNodePositions(
    List<RadarTopologyNode> nodes,
    Size plotSize,
  ) {
    final cx = plotSize.width / 2;
    final cy = plotSize.height / 2;
    final maxRx = math.max(36.0, plotSize.width * 0.37);
    final maxRy = math.max(28.0, plotSize.height * 0.34);

    final map = <String, Offset>{};
    for (final node in nodes) {
      final rad = node.angleDegrees * math.pi / 180.0;
      final r = node.radiusRatio.clamp(0.24, 0.90);
      final x = (cx + math.cos(rad) * maxRx * r).clamp(
        48.0,
        plotSize.width - 48.0,
      );
      final y = (cy + math.sin(rad) * maxRy * r).clamp(
        26.0,
        plotSize.height - 28.0,
      );
      map[node.id] = Offset(x, y);
    }
    return map;
  }

  static Color _accentColor(String accent) {
    switch (accent) {
      case 'tertiary':
        return const Color(0xFF4AE176);
      case 'secondary':
        return const Color(0xFFADC6FF);
      default:
        return const Color(0xFFD0BCFF);
    }
  }
}

class _RadarNodeMarker extends StatelessWidget {
  const _RadarNodeMarker({
    super.key,
    required this.node,
    required this.center,
    required this.maxWidth,
    required this.isSelected,
    required this.isDark,
    required this.onTap,
  });

  final RadarTopologyNode node;
  final Offset center;
  final double maxWidth;
  final bool isSelected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = SonicRadarMap._accentColor(node.accent);
    const markerWidth = 104.0;
    final left = (center.dx - markerWidth / 2)
        .clamp(4.0, math.max(4.0, maxWidth - markerWidth - 4.0))
        .toDouble();
    final top = math.max(4.0, center.dy - (isSelected ? 18.0 : 14.0));

    final circleBg = isSelected
        ? const Color(0xFFD0BCFF)
        : (node.accent == 'tertiary'
              ? const Color(0xFF00A74B)
              : (isDark ? const Color(0xFF34343E) : AppColors.surfaceLight));
    final iconColor = isSelected
        ? const Color(0xFF3C0091)
        : (node.accent == 'tertiary' ? const Color(0xFF003915) : accent);

    return Positioned(
      left: left,
      top: top,
      width: markerWidth,
      child: Semantics(
        button: true,
        selected: isSelected,
        label: '${node.label} cluster, ${node.trackCount} tracks',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: isSelected ? 34 : 28,
                height: isSelected ? 34 : 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: circleBg,
                  boxShadow: isSelected
                      ? <BoxShadow>[
                          BoxShadow(
                            color: const Color(0xFFD0BCFF)
                                .withValues(alpha: 0.28),
                            blurRadius: 10,
                            spreadRadius: 2,
                          ),
                        ]
                      : null,
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFFE9DDFF)
                        : accent.withValues(alpha: 0.55),
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Icon(
                  _iconForKey(node.iconKey),
                  size: 16,
                  color: iconColor,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark
                            ? const Color(0xFF34343E)
                            : theme.colorScheme.primaryContainer)
                      : (isDark
                            ? const Color(0xFF13121C).withValues(alpha: 0.78)
                            : theme.colorScheme.surface.withValues(alpha: 0.9)),
                  borderRadius: BorderRadius.circular(AppDimensions.radiusFull),
                ),
                child: Text(
                  node.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected
                        ? const Color(0xFFD0BCFF)
                        : (node.accent == 'tertiary'
                              ? const Color(0xFF4AE176)
                              : theme.colorScheme.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _iconForKey(String key) {
    switch (key) {
      case 'terminal':
        return Icons.terminal_rounded;
      case 'spa':
        return Icons.spa_outlined;
      case 'tune':
        return Icons.tune_rounded;
      default:
        return Icons.waves_rounded;
    }
  }
}

class _SonicRadarPainter extends CustomPainter {
  const _SonicRadarPainter({
    required this.plotSize,
    required this.nodes,
    required this.edges,
    required this.positions,
    required this.highlightedNodeId,
    required this.isPolarRadarView,
    required this.isDark,
  });

  final Size plotSize;
  final List<RadarTopologyNode> nodes;
  final List<RadarTopologyEdge> edges;
  final Map<String, Offset> positions;
  final String? highlightedNodeId;
  final bool isPolarRadarView;
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    // 1. Subtle coordinate dot matrix matching Stitch SVG `radarGrid`
    final dotPaint = Paint()
      ..color = (isDark ? const Color(0xFFCBC3D7) : const Color(0xFF57606F))
          .withValues(alpha: 0.16);
    const step = 28.0;
    for (double x = step / 2; x < size.width; x += step) {
      for (double y = step / 2; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 0.9, dotPaint);
      }
    }

    final center = Offset(plotSize.width / 2, plotSize.height / 2);

    // 2. Concentric Polar Radar Rings + Radial Spokes
    if (isPolarRadarView) {
      final maxRadius = math.min(plotSize.width * 0.41, plotSize.height * 0.44);
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0
        ..color = const Color(0xFF8B5CF6).withValues(alpha: 0.18);

      final coreWashPaint = Paint()
        ..shader = RadialGradient(
          colors: <Color>[
            const Color(0xFF8B5CF6).withValues(alpha: 0.14),
            const Color(0xFF8B5CF6).withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: maxRadius));
      canvas.drawCircle(center, maxRadius, coreWashPaint);

      for (final factor in const <double>[0.36, 0.68, 1.0]) {
        canvas.drawCircle(center, maxRadius * factor, ringPaint);
      }

      final axisPaint = Paint()
        ..strokeWidth = 0.8
        ..color = const Color(0xFFCBC3D7).withValues(alpha: 0.10);
      canvas.drawLine(
        Offset(center.dx - maxRadius, center.dy),
        Offset(center.dx + maxRadius, center.dy),
        axisPaint,
      );
      canvas.drawLine(
        Offset(center.dx, center.dy - maxRadius),
        Offset(center.dx, center.dy + maxRadius),
        axisPaint,
      );

      // Draw subtle affinity spokes from center to preferred core nodes.
      final spokePaint = Paint()
        ..strokeWidth = 1.1
        ..color = const Color(0xFFD0BCFF).withValues(alpha: 0.28);
      for (final node in nodes) {
        final pos = positions[node.id];
        if (pos != null && (node.isPreferred || node.id == highlightedNodeId)) {
          _drawDashedLine(canvas, center, pos, spokePaint, dash: 4, gap: 4);
        }
      }
    }

    // 3. Neural Constellation Edges between related clusters
    for (final edge in edges) {
      final start = positions[edge.fromId];
      final end = positions[edge.toId];
      if (start == null || end == null) continue;

      final isActiveEdge =
          highlightedNodeId != null &&
          (edge.fromId == highlightedNodeId || edge.toId == highlightedNodeId);

      final edgePaint = Paint()
        ..strokeWidth = isActiveEdge ? 1.6 : 1.1
        ..color = isActiveEdge
            ? const Color(0xFFD0BCFF).withValues(alpha: 0.65)
            : const Color(0xFF8B5CF6).withValues(alpha: 0.30);

      if (edge.dashed) {
        _drawDashedLine(canvas, start, end, edgePaint, dash: 5, gap: 4);
      } else {
        canvas.drawLine(start, end, edgePaint);
      }
    }
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset start,
    Offset end,
    Paint paint, {
    required double dash,
    required double gap,
  }) {
    final total = (end - start).distance;
    if (total <= 0) return;
    final dir = (end - start) / total;
    var cursor = 0.0;
    while (cursor < total) {
      final segEnd = math.min(cursor + dash, total);
      canvas.drawLine(start + dir * cursor, start + dir * segEnd, paint);
      cursor += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _SonicRadarPainter oldDelegate) {
    return oldDelegate.nodes != nodes ||
        oldDelegate.edges != edges ||
        oldDelegate.highlightedNodeId != highlightedNodeId ||
        oldDelegate.isPolarRadarView != isPolarRadarView ||
        oldDelegate.isDark != isDark ||
        oldDelegate.plotSize != plotSize;
  }
}
