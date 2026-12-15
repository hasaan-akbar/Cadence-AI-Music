import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../models/notification_model.dart';

/// Stitch-styled notification card row displaying category icon, unread dot,
/// timestamp, body, deep-link indicator, and delete action (SRS FR-NOT-01,
/// Screen 26).
class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.notification,
    this.onTap,
    this.onDelete,
  });

  final NotificationModel notification;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final meta = _CategoryVisual.fromType(notification.type, isDark);

    final bgColor = notification.isRead
        ? (isDark ? const Color(0xFF1F1F28) : theme.colorScheme.surface)
        : (isDark
              ? const Color(0xFF252336)
              : theme.colorScheme.primaryContainer.withValues(alpha: 0.28));
    final borderColor = notification.isRead
        ? (isDark ? const Color(0xFF2C2B3B) : theme.colorScheme.outlineVariant)
        : (isDark
              ? const Color(0xFFA078FF).withValues(alpha: 0.45)
              : AppColors.primary.withValues(alpha: 0.45));
    final secondaryColor = isDark
        ? const Color(0xFFCBC3D7)
        : theme.colorScheme.onSurfaceVariant;
    final mutedColor = isDark
        ? const Color(0xFF958EA0)
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 10, 13),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: meta.accent.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(meta.icon, size: 20, color: meta.accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        if (!notification.isRead) ...<Widget>[
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(right: 6),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFFA078FF)
                                  : AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                        Flexible(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: meta.accent.withValues(
                                alpha: isDark ? 0.14 : 0.10,
                              ),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              meta.label.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: meta.accent,
                                fontWeight: FontWeight.w700,
                                fontSize: 10,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _formatRelativeTime(notification.createdAt),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: mutedColor,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      notification.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: notification.isRead
                            ? FontWeight.w500
                            : FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      notification.body,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: secondaryColor,
                        fontSize: 12.5,
                        height: 1.4,
                      ),
                    ),
                    if (notification.deepLink != null &&
                        notification.deepLink!.trim().isNotEmpty) ...<Widget>[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              'View details',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isDark
                                    ? const Color(0xFFD0BCFF)
                                    : AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 11,
                            color: isDark
                                ? const Color(0xFFD0BCFF)
                                : AppColors.primary,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (onDelete != null) ...<Widget>[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Delete notification',
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  onPressed: onDelete,
                  icon: Icon(Icons.close_rounded, size: 18, color: mutedColor),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static String _formatRelativeTime(DateTime createdAt) {
    final now = DateTime.now().toUtc();
    final diff = now.difference(createdAt.toUtc());
    if (diff.isNegative || diff.inSeconds < 60) {
      return 'Just now';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    }
    if (diff.inDays < 7) {
      return '${diff.inDays}d ago';
    }
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final local = createdAt.toLocal();
    return '${months[local.month - 1]} ${local.day}';
  }
}

class _CategoryVisual {
  const _CategoryVisual({
    required this.label,
    required this.icon,
    required this.accent,
  });

  final String label;
  final IconData icon;
  final Color accent;

  static _CategoryVisual fromType(String type, bool isDark) {
    switch (type.trim().toLowerCase()) {
      case 'releases':
        return _CategoryVisual(
          label: 'Releases',
          icon: Icons.album_rounded,
          accent: isDark ? const Color(0xFFD0BCFF) : AppColors.primary,
        );
      case 'ai_studio':
        return _CategoryVisual(
          label: 'AI Studio',
          icon: Icons.auto_awesome_rounded,
          accent: isDark ? const Color(0xFFA078FF) : AppColors.primaryDark,
        );
      case 'discovery':
        return _CategoryVisual(
          label: 'Discovery',
          icon: Icons.explore_rounded,
          accent: isDark ? const Color(0xFFADC6FF) : AppColors.secondary,
        );
      default:
        return _CategoryVisual(
          label: 'System',
          icon: Icons.shield_outlined,
          accent: isDark ? const Color(0xFF22C55E) : AppColors.success,
        );
    }
  }
}
