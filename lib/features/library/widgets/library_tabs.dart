import 'package:flutter/material.dart';

/// Category tabs within the user's library.
class LibraryTabs extends StatelessWidget {
  const LibraryTabs({super.key, required this.controller});

  final TabController controller;

  @override
  Widget build(BuildContext context) {
    return TabBar(
      controller: controller,
      tabs: const [
        Tab(text: 'Playlists'),
        Tab(text: 'Liked Songs'),
        Tab(text: 'Albums'),
        Tab(text: 'Artists'),
      ],
    );
  }
}
