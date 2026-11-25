import 'package:flutter/material.dart';

import '../../../core/theme/app_dimensions.dart';

/// Persistent docked mini-player bar.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({
    super.key,
    required this.title,
    required this.artistName,
    this.onTap,
    this.onPlayPause,
  });

  final String title;
  final String artistName;
  final VoidCallback? onTap;
  final VoidCallback? onPlayPause;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppDimensions.miniPlayerHeight,
      child: Material(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: ListTile(
          onTap: onTap,
          title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            artistName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: IconButton(
            onPressed: onPlayPause,
            icon: const Icon(Icons.play_arrow),
          ),
        ),
      ),
    );
  }
}
