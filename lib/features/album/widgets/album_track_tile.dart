import 'package:flutter/material.dart';

/// Track row displaying track number and title inside an album view.
class AlbumTrackTile extends StatelessWidget {
  const AlbumTrackTile({
    super.key,
    required this.trackNumber,
    required this.title,
    this.durationLabel,
    this.onTap,
  });

  final int trackNumber;
  final String title;
  final String? durationLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Text('$trackNumber'),
      title: Text(title),
      trailing: durationLabel != null ? Text(durationLabel!) : null,
    );
  }
}
