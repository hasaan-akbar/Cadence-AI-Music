import 'package:flutter/material.dart';

/// Badge indicating whether lyrics are time-synced.
class LyricsSyncIndicator extends StatelessWidget {
  const LyricsSyncIndicator({super.key, this.isSynced = false});

  final bool isSynced;

  @override
  Widget build(BuildContext context) {
    return Chip(label: Text(isSynced ? 'Synced Lyrics' : 'Plain Lyrics'));
  }
}
