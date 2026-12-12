import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';
import '../../../core/widgets/app_empty_state.dart';

/// Empty or sign-in-required state shown when the user's library has no saved
/// content or the user is browsing as a guest (SRS BR-001, Screen 14/23).
class LibraryEmptyState extends StatelessWidget {
  const LibraryEmptyState({
    super.key,
    this.title = 'Your Library is Empty',
    this.subtitle =
        'Save songs, albums, followed artists, and playlists to access them '
        'here.',
    this.icon = Icons.library_music_outlined,
    this.primaryLabel,
    this.onPrimaryAction,
    this.secondaryLabel,
    this.onSecondaryAction,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String? primaryLabel;
  final VoidCallback? onPrimaryAction;
  final String? secondaryLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      icon: icon,
      title: title,
      subtitle: subtitle,
      action: (primaryLabel != null || secondaryLabel != null)
          ? Wrap(
              alignment: WrapAlignment.center,
              spacing: AppDimensions.sm,
              runSpacing: AppDimensions.sm,
              children: [
                if (primaryLabel != null && onPrimaryAction != null)
                  ElevatedButton(
                    onPressed: onPrimaryAction,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFD0BCFF),
                      foregroundColor: const Color(0xFF3C0091),
                    ),
                    child: Text(primaryLabel!),
                  ),
                if (secondaryLabel != null && onSecondaryAction != null)
                  OutlinedButton(
                    onPressed: onSecondaryAction,
                    child: Text(secondaryLabel!),
                  ),
              ],
            )
          : null,
    );
  }
}
