import 'package:flutter/material.dart';

import '../../../core/utils/duration_utils.dart';

/// Seekable progress slider with elapsed and total duration labels.
class PlayerProgressBar extends StatelessWidget {
  const PlayerProgressBar({
    super.key,
    required this.position,
    required this.duration,
    this.onSeek,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration>? onSeek;

  @override
  Widget build(BuildContext context) {
    final maxSeconds = duration.inSeconds > 0
        ? duration.inSeconds.toDouble()
        : 1.0;
    final currentSeconds = position.inSeconds
        .clamp(0, duration.inSeconds)
        .toDouble();

    return Column(
      children: [
        Slider(
          value: currentSeconds,
          max: maxSeconds,
          onChanged: onSeek != null
              ? (value) => onSeek!(Duration(seconds: value.round()))
              : null,
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(DurationUtils.formatTrackDuration(position)),
            Text(DurationUtils.formatTrackDuration(duration)),
          ],
        ),
      ],
    );
  }
}
