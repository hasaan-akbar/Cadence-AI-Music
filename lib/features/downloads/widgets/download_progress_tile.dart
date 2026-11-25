import 'package:flutter/material.dart';

import '../models/download_model.dart';

/// List tile showing download progress for a track.
class DownloadProgressTile extends StatelessWidget {
  const DownloadProgressTile({super.key, required this.download});

  final DownloadModel download;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(download.title),
      subtitle: LinearProgressIndicator(value: download.progress),
      trailing: Icon(
        download.isCompleted ? Icons.download_done : Icons.downloading,
      ),
    );
  }
}
