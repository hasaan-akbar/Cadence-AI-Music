import 'package:flutter/material.dart';

/// Displays the active track's title and artist metadata.
class PlayerTrackInfo extends StatelessWidget {
  const PlayerTrackInfo({
    super.key,
    required this.title,
    required this.artistName,
  });

  final String title;
  final String artistName;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
        Text(artistName, style: Theme.of(context).textTheme.bodyMedium),
      ],
    );
  }
}
