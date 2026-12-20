import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_dimensions.dart';
import '../theme/app_text_styles.dart';
import 'cadence_logo_widget.dart';

/// Quick-start item rendered inside [AppEmptyState.suggestions] when backed by
/// real application data or supported navigation shortcuts.
class AppEmptyStateSuggestion {
  const AppEmptyStateSuggestion({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.trailingIcon = Icons.arrow_forward_rounded,
    this.accentColor,
    this.itemKey,
    this.trailingTooltip,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final IconData trailingIcon;
  final Color? accentColor;
  final Key? itemKey;
  final String? trailingTooltip;
}

/// Reusable Cadence AI empty-state view aligned with Stitch
/// `cadence_ai_empty_states`, `DESIGN.md`, and SRS Screen 14.
///
/// Backwards-compatible with simple `AppEmptyState(title:, subtitle:, icon:, action:)`
/// calls across the codebase, while supporting the full Stitch empty-state
/// composition when [framed] or rich slots ([statusLabel], [primaryLabel],
/// [secondaryLabel], [suggestions], [tipMessage]) are supplied.
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.title,
    this.subtitle,
    this.icon = Icons.library_music_outlined,
    this.action,
    this.framed = false,
    this.compact = false,
    this.showBrandLogo = false,
    this.statusLabel,
    this.statusDetail,
    this.primaryLabel,
    this.primaryIcon,
    this.onPrimaryAction,
    this.primaryButtonKey,
    this.secondaryLabel,
    this.secondaryIcon,
    this.onSecondaryAction,
    this.secondaryButtonKey,
    this.suggestionsTitle,
    this.suggestionsSubtitle,
    this.suggestions = const <AppEmptyStateSuggestion>[],
    this.tipMessage,
    this.tipActionLabel,
    this.onTipAction,
    this.tipActionKey,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget? action;

  /// Wraps the hero empty state inside a Cadence AI tonal surface container.
  final bool framed;

  /// Reduces vertical spacing and emblem size for tighter layout regions.
  final bool compact;

  /// Displays a subtle compact Cadence AI brand logo mark above the empty-state emblem.
  final bool showBrandLogo;

  /// Optional live status indicator bar (only pass real runtime data).
  final String? statusLabel;
  final String? statusDetail;

  /// Optional full-width primary violet CTA button.
  final String? primaryLabel;
  final IconData? primaryIcon;
  final VoidCallback? onPrimaryAction;
  final Key? primaryButtonKey;

  /// Optional full-width secondary tonal CTA button.
  final String? secondaryLabel;
  final IconData? secondaryIcon;
  final VoidCallback? onSecondaryAction;
  final Key? secondaryButtonKey;

  /// Optional quick-start recommendations backed by real catalogue/app routes.
  final String? suggestionsTitle;
  final String? suggestionsSubtitle;
  final List<AppEmptyStateSuggestion> suggestions;

  /// Optional guidance tip callout with shortcut action (e.g., Storage Settings).
  final String? tipMessage;
  final String? tipActionLabel;
  final VoidCallback? onTipAction;
  final Key? tipActionKey;

  static const Color _surfaceLow = Color(0xFF1B1B24);
  static const Color _surfaceContainer = Color(0xFF1F1F28);
  static const Color _surfaceHigh = Color(0xFF292933);
  static const Color _surfaceHighest = Color(0xFF34343E);
  static const Color _borderSubtle = Color(0xFF494454);
  static const Color _primaryViolet = Color(0xFFD0BCFF);
  static const Color _onPrimary = Color(0xFF3C0091);
  static const Color _signalGreen = Color(0xFF4AE176);
  static const Color _textPrimary = Color(0xFFE4E1EE);
  static const Color _textSecondary = Color(0xFFCBC3D7);

  bool get _hasRichSections =>
      framed ||
      (statusLabel != null && statusLabel!.trim().isNotEmpty) ||
      suggestions.isNotEmpty ||
      (tipMessage != null && tipMessage!.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    if (!_hasRichSections) {
      final content = Padding(
        padding: EdgeInsets.all(
          compact ? AppDimensions.md : AppDimensions.lg,
        ),
        child: _buildHeroContent(context, isDark, isFramed: false),
      );
      return LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxHeight.isFinite) {
            return Center(
              child: SingleChildScrollView(child: content),
            );
          }
          return Center(child: content);
        },
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (statusLabel != null && statusLabel!.trim().isNotEmpty) ...<Widget>[
          _EmptyStateStatusBar(
            label: statusLabel!,
            detail: statusDetail,
            isDark: isDark,
          ),
          const SizedBox(height: 14),
        ],
        Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 16 : 22,
            vertical: compact ? 20 : 26,
          ),
          decoration: BoxDecoration(
            color: isDark ? _surfaceContainer : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isDark
                  ? _borderSubtle.withValues(alpha: 0.35)
                  : theme.colorScheme.outlineVariant,
            ),
          ),
          child: _buildHeroContent(context, isDark, isFramed: true),
        ),
        if (suggestions.isNotEmpty) ...<Widget>[
          const SizedBox(height: 18),
          _EmptyStateSuggestionsSection(
            title: suggestionsTitle ?? 'Quick Start',
            subtitle: suggestionsSubtitle,
            suggestions: suggestions,
            isDark: isDark,
          ),
        ],
        if (tipMessage != null && tipMessage!.trim().isNotEmpty) ...<Widget>[
          const SizedBox(height: 14),
          _EmptyStateTipCallout(
            message: tipMessage!,
            actionLabel: tipActionLabel,
            onAction: onTipAction,
            actionKey: tipActionKey,
            isDark: isDark,
          ),
        ],
      ],
    );
  }

  Widget _buildHeroContent(
    BuildContext context,
    bool isDark, {
    required bool isFramed,
  }) {
    final theme = Theme.of(context);
    final titleColor = isDark ? _textPrimary : theme.colorScheme.onSurface;
    final subtitleColor = isDark
        ? _textSecondary
        : theme.colorScheme.onSurfaceVariant;
    final double emblemSize = compact ? 76 : (isFramed ? 116 : 88);

    final hasBuiltInButtons =
        (primaryLabel != null && onPrimaryAction != null) ||
        (secondaryLabel != null && onSecondaryAction != null);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        if (showBrandLogo) ...<Widget>[
          const CadenceLogoWidget(
            width: 36,
            height: 36,
            circular: true,
            showFrame: true,
            padding: EdgeInsets.all(1.5),
          ),
          SizedBox(height: compact ? 8 : 12),
        ],
        _AcousticEmptyEmblem(icon: icon, size: emblemSize, isDark: isDark),
        SizedBox(height: compact ? 12 : 16),
        Text(
          title,
          style:
              (isFramed
                      ? theme.textTheme.headlineSmall
                      : theme.textTheme.titleMedium)
                  ?.copyWith(
                    fontFamily: AppFonts.display,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
          textAlign: TextAlign.center,
        ),
        if (subtitle != null && subtitle!.trim().isNotEmpty) ...<Widget>[
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              subtitle!,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontSize: compact ? 13 : 14,
                color: subtitleColor,
                height: 1.45,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ],
        if (hasBuiltInButtons) ...<Widget>[
          SizedBox(height: compact ? 16 : 20),
          if (primaryLabel != null && onPrimaryAction != null)
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                key: primaryButtonKey,
                onPressed: onPrimaryAction,
                style: FilledButton.styleFrom(
                  backgroundColor: _primaryViolet,
                  foregroundColor: _onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (primaryIcon != null) ...<Widget>[
                      Icon(primaryIcon, size: 18),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        primaryLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          if (secondaryLabel != null && onSecondaryAction != null) ...<Widget>[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.tonal(
                key: secondaryButtonKey,
                onPressed: onSecondaryAction,
                style: FilledButton.styleFrom(
                  backgroundColor: isDark
                      ? _surfaceHigh
                      : theme.colorScheme.surfaceContainerHighest,
                  foregroundColor: titleColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppDimensions.radiusMd),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (secondaryIcon != null) ...<Widget>[
                      Icon(secondaryIcon, size: 18),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        secondaryLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
        if (action != null) ...<Widget>[
          SizedBox(height: compact ? 14 : 18),
          action!,
        ],
      ],
    );
  }
}

class _AcousticEmptyEmblem extends StatelessWidget {
  const _AcousticEmptyEmblem({
    required this.icon,
    required this.size,
    required this.isDark,
  });

  final IconData icon;
  final double size;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = isDark
        ? AppEmptyState._primaryViolet
        : theme.colorScheme.primary;
    final ringColor = isDark
        ? AppEmptyState._borderSubtle
        : theme.colorScheme.outlineVariant;
    final outerCircle = size * 0.56;
    final innerCircle = size * 0.36;

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Positioned.fill(
            child: CustomPaint(
              painter: _ConcentricAcousticRingsPainter(
                outerRingColor: ringColor.withValues(alpha: 0.45),
                middleRingColor: ringColor.withValues(alpha: 0.3),
                innerRingColor: primaryColor.withValues(alpha: 0.55),
              ),
            ),
          ),
          Container(
            width: outerCircle,
            height: outerCircle,
            decoration: BoxDecoration(
              color: isDark
                  ? AppEmptyState._surfaceHighest
                  : theme.colorScheme.surfaceContainerHighest,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Container(
              width: innerCircle,
              height: innerCircle,
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon, color: primaryColor, size: size * 0.24),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConcentricAcousticRingsPainter extends CustomPainter {
  const _ConcentricAcousticRingsPainter({
    required this.outerRingColor,
    required this.middleRingColor,
    required this.innerRingColor,
  });

  final Color outerRingColor;
  final Color middleRingColor;
  final Color innerRingColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (!size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return;
    }
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = math.min(size.width, size.height) / 2;
    if (!maxRadius.isFinite || maxRadius <= 0) {
      return;
    }

    // Outer dashed ring
    _drawDashedCircle(
      canvas,
      center: center,
      radius: maxRadius * 0.94,
      paint: Paint()
        ..color = outerRingColor
        ..strokeWidth = 1.3
        ..style = PaintingStyle.stroke,
      dashCount: 28,
    );

    // Middle solid hairline ring
    canvas.drawCircle(
      center,
      maxRadius * 0.74,
      Paint()
        ..color = middleRingColor
        ..strokeWidth = 1.2
        ..style = PaintingStyle.stroke,
    );

    // Inner violet dashed ring
    _drawDashedCircle(
      canvas,
      center: center,
      radius: maxRadius * 0.52,
      paint: Paint()
        ..color = innerRingColor
        ..strokeWidth = 1.1
        ..style = PaintingStyle.stroke,
      dashCount: 20,
    );
  }

  void _drawDashedCircle(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Paint paint,
    required int dashCount,
  }) {
    if (!radius.isFinite || radius <= 0 || dashCount <= 0) {
      return;
    }
    final rect = Rect.fromCircle(center: center, radius: radius);
    final step = (2 * math.pi) / dashCount;
    final sweep = step * 0.48;
    final path = Path();
    for (var i = 0; i < dashCount; i++) {
      path.addArc(rect, i * step, sweep);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _ConcentricAcousticRingsPainter oldDelegate) {
    return outerRingColor != oldDelegate.outerRingColor ||
        middleRingColor != oldDelegate.middleRingColor ||
        innerRingColor != oldDelegate.innerRingColor;
  }
}

class _EmptyStateStatusBar extends StatelessWidget {
  const _EmptyStateStatusBar({
    required this.label,
    required this.detail,
    required this.isDark,
  });

  final String label;
  final String? detail;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark
            ? AppEmptyState._surfaceHigh
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 8,
            height: 8,
            decoration: const BoxDecoration(
              color: AppEmptyState._signalGreen,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              label.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.7,
                color: AppEmptyState._signalGreen,
              ),
            ),
          ),
          if (detail != null && detail!.trim().isNotEmpty) ...<Widget>[
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                detail!,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: isDark
                      ? AppEmptyState._textSecondary
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyStateSuggestionsSection extends StatelessWidget {
  const _EmptyStateSuggestionsSection({
    required this.title,
    required this.subtitle,
    required this.suggestions,
    required this.isDark,
  });

  final String title;
  final String? subtitle;
  final List<AppEmptyStateSuggestion> suggestions;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontFamily: AppFonts.display,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppEmptyState._textPrimary
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (subtitle != null && subtitle!.trim().isNotEmpty) ...<Widget>[
                const SizedBox(width: 8),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? AppEmptyState._textSecondary
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < suggestions.length; i++) ...<Widget>[
          _SuggestionCard(suggestion: suggestions[i], isDark: isDark),
          if (i < suggestions.length - 1) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard({required this.suggestion, required this.isDark});

  final AppEmptyStateSuggestion suggestion;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent =
        suggestion.accentColor ??
        (isDark ? AppEmptyState._primaryViolet : theme.colorScheme.primary);

    return Material(
      color: isDark
          ? AppEmptyState._surfaceLow
          : theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        key: suggestion.itemKey,
        onTap: suggestion.onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isDark
                      ? AppEmptyState._surfaceHigh
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(suggestion.icon, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      suggestion.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? AppEmptyState._textPrimary
                            : theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      suggestion.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isDark
                            ? AppEmptyState._textSecondary
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: suggestion.trailingTooltip ?? suggestion.title,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppEmptyState._surfaceHighest
                        : theme.colorScheme.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    suggestion.trailingIcon,
                    size: 19,
                    color: isDark
                        ? AppEmptyState._primaryViolet
                        : theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyStateTipCallout extends StatelessWidget {
  const _EmptyStateTipCallout({
    required this.message,
    required this.actionLabel,
    required this.onAction,
    required this.actionKey,
    required this.isDark,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Key? actionKey;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primaryColor = isDark
        ? AppEmptyState._primaryViolet
        : theme.colorScheme.primary;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? AppEmptyState._surfaceLow
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? AppEmptyState._borderSubtle.withValues(alpha: 0.3)
              : theme.colorScheme.outlineVariant,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.info_outline_rounded,
              size: 19,
              color: primaryColor,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isDark
                        ? AppEmptyState._textSecondary
                        : theme.colorScheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                if (actionLabel != null && onAction != null) ...<Widget>[
                  const SizedBox(height: 8),
                  InkWell(
                    key: actionKey,
                    onTap: onAction,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              actionLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: primaryColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 15,
                            color: primaryColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
