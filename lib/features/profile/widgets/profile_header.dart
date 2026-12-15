import 'package:flutter/material.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_network_image.dart';

/// Editorial dark-mode header card displaying the authenticated user's avatar,
/// display name, handle with copy action, plan tier pill, bio, and profile
/// actions (Stitch `cadence_ai_user_profile`, SRS FR-AUTH-05).
class ProfileHeader extends StatelessWidget {
  const ProfileHeader({
    super.key,
    required this.displayName,
    this.bio,
    this.avatarUrl,
    this.handle,
    this.email,
    this.planLabel,
    this.initials,
    this.isEmailVerified = false,
    this.memberSince,
    this.onCopyHandle,
    this.onEditProfile,
    this.onShareProfile,
  });

  final String displayName;
  final String? bio;
  final String? avatarUrl;
  final String? handle;
  final String? email;
  final String? planLabel;
  final String? initials;
  final bool isEmailVerified;
  final DateTime? memberSince;
  final VoidCallback? onCopyHandle;
  final VoidCallback? onEditProfile;
  final VoidCallback? onShareProfile;

  String get _computedInitials {
    if (initials != null && initials!.trim().isNotEmpty) {
      return initials!.trim().toUpperCase();
    }
    final parts = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList(growable: false);
    if (parts.isEmpty) return 'C';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  String? get _formattedMemberSince {
    final dt = memberSince;
    if (dt == null) return null;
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
    return 'Member since ${months[(dt.month - 1).clamp(0, 11)]} ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF1B1B24)
        : theme.colorScheme.surface;
    final borderColor = isDark
        ? const Color(0xFF2E2C3E)
        : theme.colorScheme.outlineVariant;
    final accentViolet = isDark ? const Color(0xFFD0BCFF) : AppColors.primary;
    final mutedText = isDark
        ? const Color(0xFFA09EB0)
        : theme.colorScheme.onSurfaceVariant;

    final formattedHandle = (handle == null || handle!.trim().isEmpty)
        ? null
        : (handle!.trim().startsWith('@')
              ? handle!.trim()
              : '@${handle!.trim()}');
    final cleanBio = bio?.trim();
    final memberLabel = _formattedMemberSince;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0xFF221E33), Color(0xFF1B1B24)],
              )
            : null,
      ),
      child: Column(
        children: <Widget>[
          // Glowing avatar with status indicator
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: <Widget>[
              Container(
                width: 98,
                height: 98,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xFFD0BCFF),
                      Color(0xFFA078FF),
                      Color(0xFF4F28B8),
                    ],
                  ),
                  boxShadow: isDark
                      ? const <BoxShadow>[
                          BoxShadow(
                            color: Color(0x45A078FF),
                            blurRadius: 24,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isDark
                        ? const Color(0xFF13121C)
                        : theme.colorScheme.surface,
                  ),
                  padding: const EdgeInsets.all(2),
                  child: _AvatarContent(
                    avatarUrl: avatarUrl,
                    initials: _computedInitials,
                  ),
                ),
              ),
              Positioned(
                right: 4,
                bottom: 4,
                child: Tooltip(
                  message: 'Active account',
                  child: Container(
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: const Color(0xFF4AE176),
                      shape: BoxShape.circle,
                      border: Border.all(color: cardColor, width: 3),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Display name + optional email verified badge
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Flexible(
                child: Text(
                  displayName.isEmpty ? 'Cadence Listener' : displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              if (isEmailVerified) ...<Widget>[
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Verified email',
                  child: Icon(
                    Icons.verified_rounded,
                    size: 18,
                    color: accentViolet,
                  ),
                ),
              ],
            ],
          ),

          // Handle pill with copy-to-clipboard action
          if (formattedHandle != null) ...<Widget>[
            const SizedBox(height: 6),
            InkWell(
              onTap: onCopyHandle,
              borderRadius: BorderRadius.circular(999),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF282538)
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        formattedHandle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: accentViolet,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (onCopyHandle != null) ...<Widget>[
                      const SizedBox(width: 6),
                      Icon(
                        Icons.copy_rounded,
                        size: 13,
                        color: accentViolet.withValues(alpha: 0.85),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],

          // Plan tier badge & email
          if (planLabel != null || (email != null && email!.isNotEmpty)) ...[
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: <Widget>[
                if (planLabel != null && planLabel!.trim().isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF3C0091).withValues(alpha: 0.42),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: const Color(0xFFA078FF).withValues(alpha: 0.45),
                      ),
                    ),
                    child: Text(
                      planLabel!.toUpperCase(),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFFE9DDFF),
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                        fontSize: 10,
                      ),
                    ),
                  ),
                if (memberLabel != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF242430)
                          : theme.colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      memberLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: mutedText,
                        fontSize: 10,
                      ),
                    ),
                  ),
              ],
            ),
          ],

          if (email != null && email!.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              email!.trim(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: mutedText),
            ),
          ],

          if (cleanBio != null && cleanBio.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Text(
              cleanBio,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isDark
                    ? const Color(0xFFD6D3E3)
                    : theme.colorScheme.onSurface,
                height: 1.4,
              ),
            ),
          ],

          if (onEditProfile != null || onShareProfile != null) ...<Widget>[
            const SizedBox(height: 16),
            Row(
              children: <Widget>[
                if (onEditProfile != null)
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: onEditProfile,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFA078FF),
                        foregroundColor: const Color(0xFF13121C),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusMd,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text(
                        'Edit Profile',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                if (onEditProfile != null && onShareProfile != null)
                  const SizedBox(width: 10),
                if (onShareProfile != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onShareProfile,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: isDark
                            ? const Color(0xFFE9DDFF)
                            : theme.colorScheme.onSurface,
                        side: BorderSide(
                          color: isDark
                              ? const Color(0xFF3E3A54)
                              : theme.colorScheme.outline,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusMd,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.share_outlined, size: 17),
                      label: const Text(
                        'Share Profile',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _AvatarContent extends StatelessWidget {
  const _AvatarContent({required this.avatarUrl, required this.initials});

  final String? avatarUrl;
  final String initials;

  @override
  Widget build(BuildContext context) {
    final cleanUrl = avatarUrl?.trim() ?? '';
    if (cleanUrl.isNotEmpty) {
      final resolvedUrl = cleanUrl.startsWith('/')
          ? '${ApiConstants.baseUrl}$cleanUrl'
          : cleanUrl;
      return ClipOval(
        child: AppNetworkImage(
          imageUrl: resolvedUrl,
          width: 88,
          height: 88,
          borderRadius: AppDimensions.radiusFull,
        ),
      );
    }

    return Container(
      width: 88,
      height: 88,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF4F28B8), Color(0xFF26174A)],
        ),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(
          color: const Color(0xFFE9DDFF),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
