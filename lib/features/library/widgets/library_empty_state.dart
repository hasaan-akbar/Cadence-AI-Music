import 'package:flutter/material.dart';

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
    this.primaryIcon,
    this.onPrimaryAction,
    this.secondaryLabel,
    this.secondaryIcon,
    this.onSecondaryAction,
    this.statusLabel,
    this.statusDetail,
    this.tipMessage,
    this.tipActionLabel,
    this.onTipAction,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final String? primaryLabel;
  final IconData? primaryIcon;
  final VoidCallback? onPrimaryAction;
  final String? secondaryLabel;
  final IconData? secondaryIcon;
  final VoidCallback? onSecondaryAction;
  final String? statusLabel;
  final String? statusDetail;
  final String? tipMessage;
  final String? tipActionLabel;
  final VoidCallback? onTipAction;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      framed: true,
      icon: icon,
      title: title,
      subtitle: subtitle,
      statusLabel: statusLabel,
      statusDetail: statusDetail,
      primaryLabel: primaryLabel,
      primaryIcon: primaryIcon,
      onPrimaryAction: onPrimaryAction,
      secondaryLabel: secondaryLabel,
      secondaryIcon: secondaryIcon,
      onSecondaryAction: onSecondaryAction,
      tipMessage: tipMessage,
      tipActionLabel: tipActionLabel,
      onTipAction: onTipAction,
    );
  }
}
