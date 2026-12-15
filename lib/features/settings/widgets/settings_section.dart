import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// Grouped editorial section of [SettingsTile] widgets under an uppercase
/// section header with optional right-aligned status/badge metadata
/// (Stitch `cadence_ai_app_settings`, `DESIGN.md`).
class SettingsSection extends StatelessWidget {
  const SettingsSection({
    super.key,
    required this.title,
    required this.children,
    this.trailing,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1F1F28)
        : theme.colorScheme.surface;
    final dividerColor = isDark
        ? const Color(0xFF2C2B3B)
        : theme.colorScheme.outlineVariant;
    final headerColor = isDark ? const Color(0xFFD0BCFF) : AppColors.primary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: headerColor,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.0,
                    fontSize: 11.5,
                  ),
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: dividerColor.withValues(alpha: 0.7)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: <Widget>[
              for (var i = 0; i < children.length; i++) ...<Widget>[
                children[i],
                if (i < children.length - 1)
                  Divider(height: 1, indent: 64, color: dividerColor),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
