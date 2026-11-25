import 'package:flutter/material.dart';

import '../widgets/artist_header.dart';

/// Screen showcasing an artist's top tracks, bio, and albums.
class ArtistProfileScreen extends StatelessWidget {
  const ArtistProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Artist Profile')),
      body: const ArtistHeader(name: 'Artist Name'),
    );
  }
}
